import PlumeAppCore
import PlumeTriageKit
import SwiftUI

/// Atelier card embedded at the top of `SavedViewEditorSheet` for natural-language
/// smart view compilation, cross-language synonym curation, and one-click apply.
struct SavedViewAiArchitectCardView: View {
    @Binding var promptText: String
    @Binding var includeCrossLanguage: Bool

    let proposal: SavedViewAiProposal?
    let currentDraftQuery: String
    let localeCode: String
    let isRunning: Bool
    let isDemoActive: Bool
    let isAiEnabled: Bool
    let errorMessage: String?
    let onRun: () -> Void
    let onSelectStarter: (SavedViewAiStarterIdea) -> Void
    let onToggleSynonym: (String) -> Void
    let onReextractSynonymsFromQuery: () -> Void
    let onApplyProposal: (SavedViewAiProposal) -> Void
    let onOpenAiSettings: () -> Void
    let onCollapse: () -> Void

    @Environment(\.plumePalette) private var palette

    private var canSubmit: Bool {
        !promptText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isRunning
    }

    private var detectedDraftKeyword: String? {
        CrossLanguageSearchEngine.extractPrimaryKeyword(from: currentDraftQuery)
    }

    private var needsManualSynonymExtraction: Bool {
        guard let keyword = detectedDraftKeyword else { return false }
        guard let proposal else { return true }
        let proposalKeyword = proposal.primaryKeyword?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if proposalKeyword.caseInsensitiveCompare(keyword) != .orderedSame {
            return true
        }
        return proposal.synonymCandidates.isEmpty
    }

    var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        VStack(alignment: .leading, spacing: 10) {
            cardHeader
            promptInputRow
            crossLanguageToggleRow
            if let keyword = detectedDraftKeyword {
                manualKeywordReextractRow(keyword: keyword)
            }
            starterIdeasRow

            if !isAiEnabled && !isDemoActive {
                aiDisabledHintRow
            }
            if let errorMessage, !errorMessage.isEmpty {
                noticeRow(errorMessage)
            }
            if let proposal {
                proposalPreviewBox(proposal)
            }
        }
        .padding(12)
        .background(
            shape.fill(palette.accentAiSoft.opacity(palette.isDark ? 0.55 : 0.72))
        )
        .overlay(
            shape.strokeBorder(
                palette.accentAi.opacity(palette.isDark ? 0.38 : 0.24),
                lineWidth: 1
            )
        )
    }

    // MARK: - Card Header

    private var cardHeader: some View {
        HStack(spacing: 6) {
            Image(systemName: "sparkles")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.accentAi)

            Text(SavedViewAiArchitectL10n.string("saved_view_ai.card.title", localeCode: localeCode))
                .plumeFont(PlumeTypography.callout)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkPrimary)

            statusBadgePill

            if proposal?.fromCache == true {
                badgePill(
                    text: SavedViewAiArchitectL10n.string("saved_view_ai.card.badge_cached", localeCode: localeCode),
                    fg: palette.inkSecondary,
                    bg: palette.surfaceCard
                )
            }

            Spacer(minLength: 4)

            PlumeIconButton(systemImage: "chevron.up", size: 22, iconSize: 10) {
                onCollapse()
            }
            .focusEffectDisabled()
        }
    }

    private var statusBadgePill: some View {
        let labelKey: String
        let fg: Color
        let bg: Color
        if proposal?.usedLiveAi == true || (isAiEnabled && !isDemoActive) {
            labelKey = "saved_view_ai.card.badge_live"
            fg = palette.accentAi
            bg = palette.surfaceCard
        } else if isDemoActive {
            labelKey = "saved_view_ai.card.badge_demo"
            fg = palette.accentWarning
            bg = palette.accentWarningSoft
        } else {
            labelKey = "saved_view_ai.card.badge_local"
            fg = palette.inkSecondary
            bg = palette.surfaceCard
        }
        return badgePill(
            text: SavedViewAiArchitectL10n.string(labelKey, localeCode: localeCode),
            fg: fg,
            bg: bg
        )
    }

    private func badgePill(text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .plumeFont(PlumeTypography.timestamp)
            .fontWeight(.medium)
            .foregroundStyle(fg)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule().fill(bg))
            .overlay(Capsule().strokeBorder(fg.opacity(0.24), lineWidth: 0.75))
    }

    // MARK: - Prompt & Toggles

    private var promptInputRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(SavedViewAiArchitectL10n.string("saved_view_ai.card.subtitle", localeCode: localeCode))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)

            HStack(spacing: 6) {
                TextField(
                    SavedViewAiArchitectL10n.string("saved_view_ai.prompt.placeholder", localeCode: localeCode),
                    text: $promptText
                )
                .textFieldStyle(.plain)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkPrimary)
                .padding(.horizontal, 9)
                .padding(.vertical, 7)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .fill(palette.surfaceCard)
                )
                .overlay(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .strokeBorder(palette.borderSubtle, lineWidth: 0.9)
                )
                .onSubmit {
                    if canSubmit { onRun() }
                }

                Button {
                    onRun()
                } label: {
                    HStack(spacing: 5) {
                        if isRunning {
                            ProgressView()
                                .controlSize(.small)
                                .scaleEffect(0.62)
                        } else {
                            Image(systemName: "wand.and.stars")
                                .font(.system(size: 10.5, weight: .semibold))
                        }
                        Text(
                            SavedViewAiArchitectL10n.string(
                                isRunning ? "saved_view_ai.prompt.generating" : "saved_view_ai.prompt.generate",
                                localeCode: localeCode
                            )
                        )
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .lineLimit(1)
                    }
                    .foregroundStyle(palette.inkOnAccent)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6.5)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(canSubmit ? palette.accentAi : palette.accentAi.opacity(0.45))
                    )
                }
                .buttonStyle(PlumePressButtonStyle())
                .focusEffectDisabled()
                .disabled(!canSubmit)
            }
        }
    }

    private var crossLanguageToggleRow: some View {
        HStack(spacing: 8) {
            Toggle(isOn: $includeCrossLanguage) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(SavedViewAiArchitectL10n.string("saved_view_ai.prompt.xlang_toggle", localeCode: localeCode))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.inkPrimary)
                    Text(SavedViewAiArchitectL10n.string("saved_view_ai.prompt.xlang_hint", localeCode: localeCode))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                }
            }
            .toggleStyle(.checkbox)
            .controlSize(.small)
            .tint(palette.accentAi)
        }
    }

    private func manualKeywordReextractRow(keyword: String) -> some View {
        let isHighlighted = needsManualSynonymExtraction
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return HStack(spacing: 8) {
            Image(systemName: "globe")
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(isHighlighted ? palette.accentAi : palette.inkSecondary)

            Text(
                SavedViewAiArchitectL10n.format(
                    "saved_view_ai.reextract.detected_keyword",
                    localeCode: localeCode,
                    keyword
                )
            )
            .plumeFont(PlumeTypography.timestamp)
            .fontWeight(isHighlighted ? .medium : .regular)
            .foregroundStyle(palette.inkPrimary)
            .lineLimit(1)
            .truncationMode(.tail)

            Spacer(minLength: 4)

            Button {
                onReextractSynonymsFromQuery()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.system(size: 9.5, weight: .semibold))
                    Text(SavedViewAiArchitectL10n.string("saved_view_ai.reextract.button", localeCode: localeCode))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .lineLimit(1)
                }
                .foregroundStyle(isHighlighted ? palette.inkOnAccent : palette.accentAi)
                .padding(.horizontal, 8.5)
                .padding(.vertical, 3.5)
                .background(
                    Capsule().fill(isHighlighted ? palette.accentAi : palette.surfaceCard)
                )
                .overlay(
                    Capsule().strokeBorder(
                        palette.accentAi.opacity(isHighlighted ? 0 : 0.35),
                        lineWidth: 0.75
                    )
                )
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
            .fixedSize(horizontal: true, vertical: false)
            .disabled(isRunning)
            .help(SavedViewAiArchitectL10n.string("saved_view_ai.reextract.help", localeCode: localeCode))
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5.5)
        .background(shape.fill(palette.surfaceCard.opacity(isHighlighted ? 0.95 : 0.72)))
        .overlay(
            shape.strokeBorder(
                isHighlighted ? palette.accentAi.opacity(0.38) : palette.borderSubtle,
                lineWidth: 0.75
            )
        )
    }

    private var starterIdeasRow: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(SavedViewAiArchitectL10n.string("saved_view_ai.starters.title", localeCode: localeCode))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)

            PlumeFlowLayout(horizontalSpacing: 5, verticalSpacing: 5) {
                ForEach(SavedViewAiStarterIdea.curatedIdeas) { idea in
                    let tint = plumeSavedViewTintColor(for: idea.color, palette: palette)
                    Button {
                        onSelectStarter(idea)
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: idea.icon)
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(tint)
                            Text(idea.localizedTitle(localeCode: localeCode))
                                .plumeFont(PlumeTypography.timestamp)
                                .fontWeight(.medium)
                                .foregroundStyle(palette.inkPrimary)
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3.5)
                        .background(Capsule().fill(palette.surfaceCard))
                        .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 0.75))
                    }
                    .buttonStyle(PlumePressButtonStyle())
                    .focusEffectDisabled()
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: - AI Disabled & Notice Rows

    private var aiDisabledHintRow: some View {
        HStack(spacing: 6) {
            Image(systemName: "info.circle")
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(palette.accentWarning)

            Text(SavedViewAiArchitectL10n.string("saved_view_ai.ai_disabled.hint", localeCode: localeCode))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 4)

            Button {
                onOpenAiSettings()
            } label: {
                Text(SavedViewAiArchitectL10n.string("saved_view_ai.ai_disabled.open_settings", localeCode: localeCode))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkOnAccent)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(palette.accentPrimary))
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
            .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 0.75))
    }

    private func noticeRow(_ message: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(palette.accentWarning)
            Text(message)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentWarningSoft))
    }

    // MARK: - Proposal Preview Box

    private func proposalPreviewBox(_ proposal: SavedViewAiProposal) -> some View {
        let tint = plumeSavedViewTintColor(for: proposal.suggestedColor, palette: palette)
        let isApplied = currentDraftQuery == proposal.structuredQuery.trimmingCharacters(in: .whitespacesAndNewlines)

        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: proposal.suggestedIcon)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(tint)
                    .frame(width: 24, height: 24)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(tint.opacity(palette.isDark ? 0.24 : 0.14))
                    )

                VStack(alignment: .leading, spacing: 1) {
                    Text(SavedViewAiArchitectL10n.string("saved_view_ai.proposal.title", localeCode: localeCode))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                    Text(proposal.suggestedName)
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                Button {
                    onApplyProposal(proposal)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: isApplied ? "checkmark" : "arrow.down.doc.fill")
                            .font(.system(size: 10, weight: .semibold))
                        Text(
                            SavedViewAiArchitectL10n.string(
                                isApplied ? "saved_view_ai.proposal.applied" : "saved_view_ai.proposal.apply",
                                localeCode: localeCode
                            )
                        )
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                    }
                    .foregroundStyle(isApplied ? palette.accentSuccess : palette.inkOnAccent)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(isApplied ? palette.accentSuccessSoft : palette.accentPrimary)
                    )
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .strokeBorder(
                                isApplied ? palette.accentSuccess.opacity(0.40) : .clear,
                                lineWidth: 0.75
                            )
                    )
                }
                .buttonStyle(PlumePressButtonStyle())
                .focusEffectDisabled()
            }

            Text(proposal.aiExplanation)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)

            if !proposal.synonymCandidates.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text(SavedViewAiArchitectL10n.string("saved_view_ai.proposal.synonyms_title", localeCode: localeCode))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)

                    PlumeFlowLayout(horizontalSpacing: 5, verticalSpacing: 5) {
                        ForEach(proposal.synonymCandidates) { candidate in
                            synonymPill(candidate)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(SavedViewAiArchitectL10n.string("saved_view_ai.proposal.query_label", localeCode: localeCode))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                Text(proposal.structuredQuery)
                    .font(.system(size: 11, weight: .regular, design: .monospaced))
                    .foregroundStyle(palette.inkPrimary)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 5)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1)
                            .fill(palette.surfaceSubtle)
                    )
            }
        }
        .padding(10)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .fill(palette.surfaceCard)
        )
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .strokeBorder(palette.borderSubtle, lineWidth: 0.75)
        )
    }

    private func synonymPill(_ candidate: SavedViewAiSynonymCandidate) -> some View {
        let isPicked = candidate.isSelected
        return Button {
            onToggleSynonym(candidate.id)
        } label: {
            HStack(spacing: 4) {
                Text(candidate.languageTag)
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundStyle(isPicked ? palette.accentAi : palette.inkTertiary)
                    .padding(.horizontal, 4)
                    .padding(.vertical, 1)
                    .background(
                        Capsule().fill(isPicked ? palette.accentAiSoft : palette.surfaceSubtle)
                    )

                Text(candidate.term)
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(isPicked ? .semibold : .regular)
                    .foregroundStyle(isPicked ? palette.inkPrimary : palette.inkSecondary)

                Image(systemName: isPicked ? "checkmark" : "plus")
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundStyle(isPicked ? palette.accentAi : palette.inkTertiary)
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(
                Capsule().fill(isPicked ? palette.accentAiSoft.opacity(0.65) : palette.surfaceSubtle)
            )
            .overlay(
                Capsule().strokeBorder(
                    isPicked ? palette.accentAi.opacity(0.45) : palette.borderSubtle,
                    lineWidth: 0.75
                )
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
    }
}

// MARK: - Plain-Language Query Explainer Strip

/// Compact bilingual plain-language breakdown of the active `draft.query` with
/// an instant one-click filter broadening action when local preview yields zero hits.
struct SavedViewQueryExplainerStripView: View {
    let explanation: SavedViewAiQueryExplanation
    let localeCode: String
    let selectedTint: Color
    let onBroadenQuery: (String) -> Void

    @Environment(\.plumePalette) private var palette

    var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                Image(systemName: "text.magnifyingglass")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(selectedTint)
                Text(SavedViewAiArchitectL10n.string("saved_view_ai.explainer.title", localeCode: localeCode))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
            }

            if !explanation.summarySentence.isEmpty {
                Text(explanation.summarySentence)
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
            }

            VStack(alignment: .leading, spacing: 3.5) {
                ForEach(explanation.bullets) { bullet in
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: bullet.icon)
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(bullet.isWarning ? palette.accentWarning : selectedTint)
                            .frame(width: 12, alignment: .center)
                            .padding(.top, 2)

                        Text(bullet.text)
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(bullet.isWarning ? palette.accentWarning : palette.inkPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }

            if let tip = explanation.broadeningTip,
               let broadened = explanation.broadenedQuery,
               !tip.isEmpty,
               !broadened.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "lightbulb.fill")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(palette.accentWarning)

                    Text(tip)
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkPrimary)
                        .fixedSize(horizontal: false, vertical: true)

                    Spacer(minLength: 4)

                    Button {
                        onBroadenQuery(broadened)
                    } label: {
                        Text(SavedViewAiArchitectL10n.string("saved_view_ai.broaden.cta", localeCode: localeCode))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.inkOnAccent)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3.5)
                            .background(Capsule().fill(palette.accentWarning))
                    }
                    .buttonStyle(PlumePressButtonStyle())
                    .focusEffectDisabled()
                    .fixedSize(horizontal: true, vertical: false)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1)
                        .fill(palette.accentWarningSoft)
                )
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(shape.fill(palette.surfaceSubtle))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 0.75))
    }
}
