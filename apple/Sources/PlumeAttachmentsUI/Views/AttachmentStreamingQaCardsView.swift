import PlumeAppCore
import PlumeAttachmentsKit
import PlumeModels
import SwiftUI

/// Compact telemetry strip showing Live/Demo/Stopped status, TTFT, throughput, and SQLite glossary hits.
struct AttachmentStreamingQaTelemetryBar: View {
    let telemetry: AttachmentStreamingQaTelemetry
    let localeCode: String
    @Environment(\.plumePalette) private var palette

    private func s(_ key: String) -> String {
        AttachmentStreamingQaL10n.string(key, localeCode: localeCode)
    }

    private func sf(_ key: String, _ args: CVarArg...) -> String {
        String(format: s(key), locale: Locale(identifier: localeCode), arguments: args)
    }

    var body: some View {
        HStack(spacing: 6) {
            if telemetry.isDemo {
                AttachmentAiStudioThemeHelpers.statusPill(
                    s("att_stream_qa.badge.demo"),
                    fg: palette.accentPrimary,
                    bg: palette.accentPrimarySoft
                )
            } else {
                AttachmentAiStudioThemeHelpers.statusPill(
                    s("att_stream_qa.badge.live"),
                    fg: palette.accentAi,
                    bg: palette.accentAiSoft
                )
            }

            if telemetry.wasCanceled {
                AttachmentAiStudioThemeHelpers.statusPill(
                    s("att_stream_qa.badge.canceled"),
                    fg: palette.accentWarning,
                    bg: palette.accentWarningSoft
                )
            }

            if let ttft = telemetry.ttftMs, ttft > 0 {
                Text(sf("att_stream_qa.telemetry.ttft", Int64(ttft)))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                    .monospacedDigit()
            }

            if telemetry.charsPerSecond >= 1 {
                Text(sf("att_stream_qa.telemetry.speed", telemetry.charsPerSecond))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                    .monospacedDigit()
            }

            if telemetry.glossaryInjectedCount > 0 {
                AttachmentAiStudioThemeHelpers.statusPill(
                    sf("att_stream_qa.telemetry.glossary_hits", Int64(telemetry.glossaryInjectedCount)),
                    fg: palette.accentSuccess,
                    bg: palette.accentSuccessSoft
                )
            }
        }
    }
}

/// Collapsible Responses API Reasoning Trace panel with live indicator and smooth expand/collapse.
struct AttachmentReasoningTraceDisclosureView: View {
    let reasoningText: String
    let isReasoningActive: Bool
    @Binding var isExpanded: Bool
    let localeCode: String

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private func s(_ key: String) -> String {
        AttachmentStreamingQaL10n.string(key, localeCode: localeCode)
    }

    private func sf(_ key: String, _ args: CVarArg...) -> String {
        String(format: s(key), locale: Locale(identifier: localeCode), arguments: args)
    }

    var body: some View {
        let trimmed = reasoningText.trimmingCharacters(in: .whitespacesAndNewlines)
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)

        VStack(alignment: .leading, spacing: 6) {
            Button {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    isExpanded.toggle()
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)

                    if isReasoningActive {
                        ProgressView().controlSize(.mini).scaleEffect(0.75)
                    } else {
                        Image(systemName: "brain.head.profile")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(palette.accentAi)
                    }

                    Text(s(isReasoningActive ? "att_stream_qa.reasoning.live" : "att_stream_qa.reasoning.title"))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.accentAi)

                    if !trimmed.isEmpty {
                        Text(sf("att_stream_qa.reasoning.chars", Int64(trimmed.count)))
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkTertiary)
                            .monospacedDigit()
                    }

                    Spacer(minLength: 4)

                    Text(s(isExpanded ? "att_stream_qa.reasoning.toggle_collapse" : "att_stream_qa.reasoning.toggle_expand"))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                }
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()

            if isExpanded && !trimmed.isEmpty {
                ScrollView(.vertical, showsIndicators: true) {
                    Text(trimmed)
                        .font(.system(size: 11, weight: .regular, design: .monospaced))
                        .foregroundStyle(palette.inkSecondary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxHeight: 110)
                .padding(8)
                .background(shape.fill(palette.surfaceCard.opacity(0.8)))
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(shape.fill(palette.accentAiSoft.opacity(palette.isDark ? 0.28 : 0.42)))
        .overlay(shape.strokeBorder(palette.accentAi.opacity(0.22), lineWidth: 1))
    }
}

/// Numeric/currency/date fact-guard verification pill.
struct AttachmentFactCheckBadgeView: View {
    let status: AttachmentFactCheckStatus
    let localeCode: String
    @Environment(\.plumePalette) private var palette

    private func s(_ key: String) -> String {
        AttachmentStreamingQaL10n.string(key, localeCode: localeCode)
    }

    private func sf(_ key: String, _ args: CVarArg...) -> String {
        String(format: s(key), locale: Locale(identifier: localeCode), arguments: args)
    }

    var body: some View {
        let presentation: (icon: String, text: String, fg: Color, bg: Color) = switch status {
        case .verified(let count):
            (
                "checkmark.shield.fill",
                sf("att_stream_qa.fact.verified", Int64(count)),
                palette.accentSuccess,
                palette.accentSuccessSoft
            )
        case .unverifiedTokens(let tokens):
            (
                "exclamationmark.shield.fill",
                sf("att_stream_qa.fact.unverified", tokens.joined(separator: ", ")),
                palette.accentWarning,
                palette.accentWarningSoft
            )
        case .noNumericClaims:
            (
                "shield.lefthalf.filled",
                s("att_stream_qa.fact.no_numeric"),
                palette.inkSecondary,
                palette.surfaceSubtle
            )
        }

        HStack(spacing: 5) {
            Image(systemName: presentation.icon)
                .font(.system(size: 10.5, weight: .semibold))
            Text(presentation.text)
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.medium)
                .lineLimit(1)
        }
        .foregroundStyle(presentation.fg)
        .padding(.horizontal, 8)
        .padding(.vertical, 3.5)
        .background(Capsule().fill(presentation.bg))
    }
}

/// Live in-flight streaming Q&A card displaying real-time reasoning trace, answer delta, and Stop control.
struct AttachmentStreamingLiveResponseCard: View {
    let question: String
    let rawStreamedText: String
    let reasoningText: String
    let telemetry: AttachmentStreamingQaTelemetry
    @Binding var isReasoningExpanded: Bool
    let localeCode: String
    let onStop: () -> Void

    @Environment(\.plumePalette) private var palette

    private func s(_ key: String) -> String {
        AttachmentStreamingQaL10n.string(key, localeCode: localeCode)
    }

    var body: some View {
        let visibleBody = AttachmentStreamingQaEngine.streamingDisplayBody(from: rawStreamedText)
        let trimmedReasoning = reasoningText.trimmingCharacters(in: .whitespacesAndNewlines)

        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Spacer(minLength: 80)
                Text(question)
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkOnAccent)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.accentPrimary))
            }

            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    AttachmentStreamingQaTelemetryBar(telemetry: telemetry, localeCode: localeCode)
                    Spacer(minLength: 4)
                    Button(action: onStop) {
                        HStack(spacing: 4) {
                            Image(systemName: "stop.fill").font(.system(size: 9.5, weight: .semibold))
                            Text(s("att_stream_qa.action.stop"))
                                .plumeFont(PlumeTypography.timestamp)
                                .fontWeight(.semibold)
                        }
                        .foregroundStyle(palette.accentDanger)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentDangerSoft))
                    }
                    .buttonStyle(PlumePressButtonStyle())
                    .focusEffectDisabled()
                }

                if telemetry.isReasoningActive || !trimmedReasoning.isEmpty {
                    AttachmentReasoningTraceDisclosureView(
                        reasoningText: reasoningText,
                        isReasoningActive: telemetry.isReasoningActive,
                        isExpanded: $isReasoningExpanded,
                        localeCode: localeCode
                    )
                }

                if visibleBody.isEmpty {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small).scaleEffect(0.8)
                        Text(s(telemetry.isReasoningActive ? "att_stream_qa.reasoning.live" : "att_stream_qa.streaming.waiting"))
                            .plumeFont(PlumeTypography.callout)
                            .foregroundStyle(palette.inkSecondary)
                    }
                    .padding(.vertical, 4)
                } else {
                    Text(visibleBody + (telemetry.isReasoningActive ? "" : " ▍"))
                        .plumeFont(PlumeTypography.callout)
                        .foregroundStyle(palette.inkPrimary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(PlumeMetrics.space3)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.accentAi.opacity(0.32), lineWidth: 1))
        }
    }
}

/// Settled Q&A turn card with collapsible reasoning trace, bilingual quote comparison,
/// fact guard badge, Markdown copy, and one-click reply compose insertion.
struct AttachmentStreamingQaTurnCard: View {
    let turn: AttachmentStreamingQaTurn
    let localeCode: String
    let onCopyMarkdown: (AttachmentStreamingQaTurn) -> Void
    let onQuoteToCompose: (AttachmentStreamingQaTurn) -> Void

    @Environment(\.plumePalette) private var palette
    @State private var isReasoningExpanded = false

    private func s(_ key: String) -> String {
        AttachmentStreamingQaL10n.string(key, localeCode: localeCode)
    }

    private func sf(_ key: String, _ args: CVarArg...) -> String {
        String(format: s(key), locale: Locale(identifier: localeCode), arguments: args)
    }

    var body: some View {
        let telemetry = AttachmentStreamingQaTelemetry(
            ttftMs: turn.ttftMs,
            elapsedMs: turn.elapsedMs,
            charsPerSecond: turn.charsPerSecond,
            glossaryInjectedCount: turn.glossaryInjectedCount,
            isStreaming: false,
            isReasoningActive: false,
            isDemo: turn.isDemo,
            wasCanceled: turn.wasCanceled
        )
        let hasReasoning = !turn.reasoningTrace.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let hasEvidence = turn.answerMode == .bilingualCited
            && (!(turn.verbatimQuote ?? "").isEmpty || !(turn.translatedQuote ?? "").isEmpty)

        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Spacer(minLength: 80)
                Text(turn.question)
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkOnAccent)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.accentPrimary))
            }

            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    AttachmentStreamingQaTelemetryBar(telemetry: telemetry, localeCode: localeCode)
                    Spacer(minLength: 4)
                    Button { onCopyMarkdown(turn) } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "doc.on.doc").font(.system(size: 10))
                            Text(s("att_stream_qa.action.copy_md")).plumeFont(PlumeTypography.timestamp)
                        }
                        .foregroundStyle(palette.inkSecondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3.5)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                    }
                    .buttonStyle(PlumePressButtonStyle())
                    .focusEffectDisabled()

                    Button { onQuoteToCompose(turn) } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "arrowshape.turn.up.left.fill").font(.system(size: 9.5))
                            Text(s("att_stream_qa.action.quote_compose"))
                                .plumeFont(PlumeTypography.timestamp)
                                .fontWeight(.semibold)
                        }
                        .foregroundStyle(palette.accentPrimary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3.5)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentPrimarySoft))
                    }
                    .buttonStyle(PlumePressButtonStyle())
                    .focusEffectDisabled()
                }

                if hasReasoning {
                    AttachmentReasoningTraceDisclosureView(
                        reasoningText: turn.reasoningTrace,
                        isReasoningActive: false,
                        isExpanded: $isReasoningExpanded,
                        localeCode: localeCode
                    )
                }

                Text(turn.answer)
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkPrimary)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)

                if hasEvidence {
                    bilingualEvidenceBlock
                }

                HStack {
                    AttachmentFactCheckBadgeView(status: turn.factCheck, localeCode: localeCode)
                    Spacer()
                }
            }
            .padding(PlumeMetrics.space3)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
    }

    private var bilingualEvidenceBlock: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "quote.opening")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
                Text(s("att_stream_qa.evidence.title"))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkSecondary)

                Spacer(minLength: 4)

                if let section = turn.sectionHint, !section.isEmpty {
                    AttachmentAiStudioThemeHelpers.statusPill(
                        sf("att_stream_qa.evidence.section", section),
                        fg: palette.inkSecondary,
                        bg: palette.surfaceCard
                    )
                }
            }

            HStack(alignment: .top, spacing: PlumeMetrics.space2) {
                if let verbatim = turn.verbatimQuote, !verbatim.isEmpty {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(s("att_stream_qa.evidence.original"))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.inkTertiary)
                        Text(verbatim)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
                    .background(shape.fill(palette.surfaceCard))
                }

                if let translated = turn.translatedQuote, !translated.isEmpty {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(s("att_stream_qa.evidence.translated"))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.accentAi)
                        Text(translated)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkPrimary)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
                    .background(shape.fill(palette.surfaceCard))
                }
            }
        }
        .padding(9)
        .background(shape.fill(palette.surfaceSubtle))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }
}

/// Mined domain glossary candidates panel with 1-click SQLite locking.
struct AttachmentMinedGlossarySectionView: View {
    let terms: [AttachmentMinedGlossaryCandidate]
    let lockingIds: Set<String>
    let isMining: Bool
    let localeCode: String
    let onLockTerm: (AttachmentMinedGlossaryCandidate) -> Void
    let onMineNow: () -> Void

    @Environment(\.plumePalette) private var palette

    private func s(_ key: String) -> String {
        AttachmentStreamingQaL10n.string(key, localeCode: localeCode)
    }

    private func sf(_ key: String, _ args: CVarArg...) -> String {
        String(format: s(key), locale: Locale(identifier: localeCode), arguments: args)
    }

    var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "character.book.closed.fill")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
                VStack(alignment: .leading, spacing: 1) {
                    Text(sf("att_stream_qa.miner.title", Int64(terms.count)))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                    Text(s("att_stream_qa.miner.subtitle"))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                }
                Spacer()
                AttachmentAiStudioThemeHelpers.secondaryActionButton(
                    icon: isMining ? "hourglass" : "wand.and.stars",
                    title: s(isMining ? "att_stream_qa.action.mining_terms" : "att_stream_qa.action.mine_terms"),
                    palette: palette,
                    action: onMineNow
                )
                .disabled(isMining)
            }

            if terms.isEmpty {
                Text(s("att_stream_qa.miner.empty"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                    .padding(.vertical, 2)
            } else {
                LazyVGrid(
                    columns: [
                        GridItem(.flexible(minimum: 260), spacing: PlumeMetrics.space2),
                        GridItem(.flexible(minimum: 260), spacing: PlumeMetrics.space2),
                    ],
                    spacing: PlumeMetrics.space2
                ) {
                    ForEach(terms) { term in
                        minedTermCard(term)
                    }
                }
            }
        }
        .padding(PlumeMetrics.space3)
        .background(shape.fill(palette.surfaceSubtle.opacity(palette.isDark ? 0.8 : 0.95)))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func minedTermCard(_ term: AttachmentMinedGlossaryCandidate) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
        let isLocking = lockingIds.contains(term.id)

        return HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Text(term.sourceTerm)
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                    if !term.domain.isEmpty {
                        AttachmentAiStudioThemeHelpers.statusPill(
                            term.domain,
                            fg: palette.inkSecondary,
                            bg: palette.surfaceSubtle
                        )
                    }
                }

                if term.preserveOriginal || term.targetTerm.isEmpty {
                    Text(s("att_stream_qa.miner.preserve_tag"))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.accentPrimary)
                } else {
                    Text("→ \(term.targetTerm)")
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.accentAi)
                        .lineLimit(1)
                }

                if !term.note.isEmpty {
                    Text(term.note)
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if term.isLockedToGlossary {
                HStack(spacing: 4) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 10.5, weight: .semibold))
                    Text(s("att_stream_qa.miner.locked"))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                }
                .foregroundStyle(palette.accentSuccess)
                .padding(.horizontal, 8)
                .padding(.vertical, 4.5)
                .background(Capsule().fill(palette.accentSuccessSoft))
            } else {
                Button { onLockTerm(term) } label: {
                    HStack(spacing: 4) {
                        if isLocking {
                            ProgressView().controlSize(.mini).scaleEffect(0.7)
                        } else {
                            Image(systemName: "lock.fill").font(.system(size: 9.5, weight: .semibold))
                        }
                        Text(s("att_stream_qa.miner.lock"))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.semibold)
                    }
                    .foregroundStyle(palette.accentPrimary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4.5)
                    .background(shape.fill(palette.accentPrimarySoft))
                }
                .buttonStyle(PlumePressButtonStyle())
                .focusEffectDisabled()
                .disabled(isLocking)
            }
        }
        .padding(9)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(term.isLockedToGlossary ? palette.accentSuccess.opacity(0.35) : palette.borderSubtle, lineWidth: 1))
    }
}
