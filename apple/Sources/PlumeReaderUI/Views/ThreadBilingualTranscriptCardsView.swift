import PlumeAppCore
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// Horizontal language-flow ribbon card showing detected per-turn languages (`EN → JA → DE → ZH`),
/// switch counts, and active glossary lock status.
package struct ThreadLanguageFlowRibbonCard: View {
    package let flowStats: ThreadLanguageFlowStats
    package let glossaryAppliedCount: Int
    package let glossaryTermsUsed: [String]
    package let localeCode: String

    @Environment(\.plumePalette) private var palette

    package init(
        flowStats: ThreadLanguageFlowStats,
        glossaryAppliedCount: Int,
        glossaryTermsUsed: [String],
        localeCode: String
    ) {
        self.flowStats = flowStats
        self.glossaryAppliedCount = glossaryAppliedCount
        self.glossaryTermsUsed = glossaryTermsUsed
        self.localeCode = localeCode
    }

    private func l(_ key: String) -> String {
        ThreadBilingualTranscriptL10n.string(key, localeCode: localeCode)
    }

    package var body: some View {
        PlumeGlassCard(cornerRadius: PlumeMetrics.radiusMd, elevation: .flat) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                HStack(spacing: PlumeMetrics.space2) {
                    Label(l("transcript.flow.title"), systemImage: "point.3.connected.trianglepath.dotted")
                        .plumeFont(PlumeTypography.sectionHeader)
                        .foregroundStyle(palette.inkSecondary)

                    Spacer()

                    summaryChip(
                        text: ThreadBilingualTranscriptL10n.format(
                            "transcript.flow.turns_count",
                            localeCode: localeCode,
                            Int64(flowStats.turnCount)
                        ),
                        fg: palette.inkSecondary,
                        bg: palette.surfaceSubtle
                    )

                    if flowStats.switchCount > 0 {
                        summaryChip(
                            text: ThreadBilingualTranscriptL10n.format(
                                "transcript.flow.switches_count",
                                localeCode: localeCode,
                                Int64(flowStats.switchCount)
                            ),
                            fg: palette.accentAi,
                            bg: palette.accentAiSoft
                        )
                    } else {
                        summaryChip(
                            text: l("transcript.flow.single_lang"),
                            fg: palette.inkTertiary,
                            bg: palette.surfaceSubtle
                        )
                    }

                    if glossaryAppliedCount > 0 {
                        summaryChip(
                            text: ThreadBilingualTranscriptL10n.format(
                                "transcript.flow.glossary_locked",
                                localeCode: localeCode,
                                Int64(glossaryAppliedCount)
                            ),
                            fg: palette.accentPrimary,
                            bg: palette.accentPrimarySoft
                        )
                    }
                }

                PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                    ForEach(Array(flowStats.turnLanguages.enumerated()), id: \.offset) { idx, lang in
                        HStack(spacing: 5) {
                            let tag = ThreadLanguageFlowStats.shortTag(for: lang)
                            let tint = languageTint(for: lang, palette: palette)
                            HStack(spacing: 4) {
                                Text("\(idx + 1)")
                                    .plumeFont(PlumeTypography.keycap)
                                    .foregroundStyle(tint.opacity(0.8))
                                Text(tag)
                                    .plumeFont(PlumeTypography.badgeCount)
                                    .foregroundStyle(tint)
                                Text(lang.nativeName)
                                    .plumeFont(PlumeTypography.caption)
                                    .foregroundStyle(palette.inkSecondary)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3.5)
                            .background(Capsule().fill(tint.opacity(palette.isDark ? 0.16 : 0.10)))
                            .overlay(Capsule().strokeBorder(tint.opacity(0.28), lineWidth: 1))

                            if idx < flowStats.turnLanguages.count - 1 {
                                Image(systemName: "arrow.right")
                                    .font(.system(size: 9.5, weight: .semibold))
                                    .foregroundStyle(palette.inkTertiary)
                            }
                        }
                    }
                }

                if !glossaryTermsUsed.isEmpty {
                    PlumeFlowLayout(horizontalSpacing: 5, verticalSpacing: 4) {
                        ForEach(glossaryTermsUsed.prefix(8), id: \.self) { term in
                            Text(term)
                                .plumeFont(PlumeTypography.timestamp)
                                .foregroundStyle(palette.accentPrimary)
                                .padding(.horizontal, 6.5)
                                .padding(.vertical, 2)
                                .background(
                                    PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                                        .fill(palette.accentPrimarySoft)
                                )
                        }
                    }
                }
            }
        }
    }

    private func summaryChip(text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .plumeFont(PlumeTypography.timestamp)
            .fontWeight(.semibold)
            .foregroundStyle(fg)
            .padding(.horizontal, 7.5)
            .padding(.vertical, 2.5)
            .background(Capsule().fill(bg))
            .lineLimit(1)
    }
}

/// Executive cross-language convergence card displaying the 1-paragraph synthesis,
/// speaker-tagged agreed points, and open questions.
package struct ThreadConvergenceBriefCard: View {
    package let brief: ThreadConvergenceBrief
    package let targetLanguage: TranslationTargetLanguage
    package let localeCode: String

    @Environment(\.plumePalette) private var palette

    package init(
        brief: ThreadConvergenceBrief,
        targetLanguage: TranslationTargetLanguage,
        localeCode: String
    ) {
        self.brief = brief
        self.targetLanguage = targetLanguage
        self.localeCode = localeCode
    }

    private func l(_ key: String) -> String {
        ThreadBilingualTranscriptL10n.string(key, localeCode: localeCode)
    }

    package var body: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            elevation: .card,
            accentBarColor: palette.accentAi,
            tint: palette.accentAi
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                HStack(spacing: 6) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(palette.accentAi)
                    Text(l("transcript.brief.title"))
                        .plumeFont(PlumeTypography.sectionHeader)
                        .foregroundStyle(palette.accentAi)
                    Spacer()
                    Text(targetLanguage.nativeName)
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkSecondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(palette.surfaceSubtle))
                }

                Text(brief.headline)
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                    .textSelection(.enabled)

                Text(brief.executiveSummary)
                    .plumeFont(PlumeTypography.body)
                    .foregroundStyle(palette.inkSecondary)
                    .textSelection(.enabled)

                if !brief.agreedPoints.isEmpty || !brief.unresolvedQuestions.isEmpty {
                    Divider().overlay(palette.borderSubtle)
                    HStack(alignment: .top, spacing: PlumeMetrics.space4) {
                        briefColumn(
                            title: l("transcript.brief.agreed_title"),
                            icon: "checkmark.circle.fill",
                            tint: palette.accentSuccess,
                            items: brief.agreedPoints,
                            emptyText: l("transcript.brief.none")
                        )
                        briefColumn(
                            title: l("transcript.brief.open_questions_title"),
                            icon: "questionmark.circle.fill",
                            tint: palette.accentWarning,
                            items: brief.unresolvedQuestions,
                            emptyText: l("transcript.brief.none")
                        )
                    }
                }
            }
        }
    }

    private func briefColumn(
        title: String,
        icon: String,
        tint: Color,
        items: [String],
        emptyText: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(tint)
                Text(title)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
            }
            if items.isEmpty {
                Text(emptyText)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkTertiary)
            } else {
                ForEach(items, id: \.self) { item in
                    HStack(alignment: .top, spacing: 6) {
                        Circle()
                            .fill(tint.opacity(0.85))
                            .frame(width: 4.5, height: 4.5)
                            .padding(.top, 5)
                        Text(item)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                            .textSelection(.enabled)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Chronological turn card rendering speaker avatar initials, timestamp, detected source language pill,
/// shift tag badge, fluent unified translation, and optional side-by-side original excerpt.
package struct ThreadBilingualTurnCard: View {
    package let turn: ThreadBilingualTurnResult
    package let targetLanguage: TranslationTargetLanguage
    package let showOriginal: Bool
    package let localeCode: String

    @Environment(\.plumePalette) private var palette

    package init(
        turn: ThreadBilingualTurnResult,
        targetLanguage: TranslationTargetLanguage,
        showOriginal: Bool,
        localeCode: String
    ) {
        self.turn = turn
        self.targetLanguage = targetLanguage
        self.showOriginal = showOriginal
        self.localeCode = localeCode
    }

    private func l(_ key: String) -> String {
        ThreadBilingualTranscriptL10n.string(key, localeCode: localeCode)
    }

    private var formattedDate: String {
        Date(timeIntervalSince1970: TimeInterval(turn.dateTs)).formatted(
            Date.FormatStyle(date: .abbreviated, time: .shortened, locale: Locale(identifier: localeCode))
        )
    }

    package var body: some View {
        let langTag = ThreadLanguageFlowStats.shortTag(for: turn.sourceLanguage)
        let langTint = languageTint(for: turn.sourceLanguage, palette: palette)
        let shiftTint = shiftColor(for: turn.shiftTag, palette: palette)

        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            elevation: turn.isFocusedMessage ? .card : .flat,
            borderColor: turn.isFocusedMessage ? palette.accentPrimary.opacity(0.45) : nil
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                HStack(spacing: PlumeMetrics.space2) {
                    ZStack {
                        Circle()
                            .fill(langTint.opacity(palette.isDark ? 0.24 : 0.14))
                        Text(turn.senderInitials)
                            .plumeFont(PlumeTypography.badgeCount)
                            .foregroundStyle(langTint)
                    }
                    .frame(width: 28, height: 28)

                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 6) {
                            Text(turn.senderName)
                                .plumeFont(PlumeTypography.rowSenderUnread)
                                .foregroundStyle(palette.inkPrimary)
                                .lineLimit(1)

                            if turn.isFocusedMessage {
                                Text(l("transcript.turn.focused_badge"))
                                    .plumeFont(PlumeTypography.keycap)
                                    .foregroundStyle(palette.accentPrimary)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 1.5)
                                    .background(Capsule().fill(palette.accentPrimarySoft))
                            }
                        }
                        Text("\(ThreadBilingualTranscriptL10n.format("transcript.turn.label", localeCode: localeCode, Int64(turn.turnIndex))) · \(formattedDate)")
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkTertiary)
                    }

                    Spacer(minLength: PlumeMetrics.space2)

                    Text(langTag)
                        .plumeFont(PlumeTypography.badgeCount)
                        .foregroundStyle(langTint)
                        .padding(.horizontal, 7.5)
                        .padding(.vertical, 2.5)
                        .background(Capsule().fill(langTint.opacity(palette.isDark ? 0.18 : 0.11)))

                    HStack(spacing: 4) {
                        Image(systemName: turn.shiftTag.systemImage)
                            .font(.system(size: 9.5, weight: .semibold))
                        Text(turn.shiftTag.localizedTitle(localeCode: localeCode))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.semibold)
                    }
                    .foregroundStyle(shiftTint)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2.5)
                    .background(Capsule().fill(shiftTint.opacity(palette.isDark ? 0.18 : 0.11)))
                }

                if showOriginal && !turn.originalExcerpt.isEmpty {
                    HStack(alignment: .top, spacing: PlumeMetrics.space3) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(ThreadBilingualTranscriptL10n.format("transcript.turn.original_label", localeCode: localeCode, langTag))
                                .plumeFont(PlumeTypography.keycap)
                                .foregroundStyle(palette.inkTertiary)
                            Text(turn.originalExcerpt)
                                .plumeFont(PlumeTypography.callout)
                                .foregroundStyle(palette.inkSecondary)
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(PlumeMetrics.space2 + 2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                .fill(palette.surfaceSubtle)
                        )

                        VStack(alignment: .leading, spacing: 4) {
                            Text(ThreadBilingualTranscriptL10n.format("transcript.turn.translated_label", localeCode: localeCode, targetLanguage.nativeName))
                                .plumeFont(PlumeTypography.keycap)
                                .foregroundStyle(palette.accentPrimary)
                            translatedBlock
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                } else {
                    translatedBlock
                }

                if !turn.keyTakeaway.isEmpty {
                    HStack(spacing: 5) {
                        Text(l("transcript.turn.takeaway_label"))
                            .plumeFont(PlumeTypography.keycap)
                            .foregroundStyle(palette.accentAi)
                        Text(turn.keyTakeaway)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                            .lineLimit(2)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(palette.accentAiSoft.opacity(0.65))
                    )
                }
            }
        }
    }

    private var translatedBlock: some View {
        Text(turn.translatedText)
            .plumeFont(PlumeTypography.body)
            .foregroundStyle(palette.inkPrimary)
            .textSelection(.enabled)
            .padding(.leading, 11)
            .padding(.vertical, 1)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .leading) {
                RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                    .fill(palette.accentPrimary.opacity(0.75))
                    .frame(width: 2.5)
            }
    }
}

private func languageTint(for lang: TranslationTargetLanguage, palette: PlumePalette) -> Color {
    switch lang {
    case .en: palette.accentPrimary
    case .ja: palette.accentAi
    case .de: palette.accentWarning
    case .zhHans: palette.accentSuccess
    case .fr: palette.accentOtp
    case .ko: palette.accentStar
    case .es: palette.accentDanger
    }
}

private func shiftColor(for tag: ThreadTurnShiftTag, palette: PlumePalette) -> Color {
    switch tag {
    case .opening: palette.inkSecondary
    case .proposal: palette.accentPrimary
    case .counter: palette.accentWarning
    case .question: palette.accentOtp
    case .approval: palette.accentSuccess
    case .escalation: palette.accentDanger
    case .update: palette.accentAi
    }
}
