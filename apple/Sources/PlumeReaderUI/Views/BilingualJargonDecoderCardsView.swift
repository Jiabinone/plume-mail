import PlumeAppCore
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// Atelier card rendering a single decoded acronym / jargon term with Glossary locking
/// and clarification reply selection.
@MainActor
package struct JargonDecodedTermCardView: View {
    package let entry: DecodedJargonEntry
    package let localeCode: String
    package let isLockedInGlossary: Bool
    package let isSelectedForClarify: Bool
    package let onToggleLock: () -> Void
    package let onToggleClarify: () -> Void
    package let onCopyNote: () -> Void

    @Environment(\.plumePalette) private var palette

    package init(
        entry: DecodedJargonEntry,
        localeCode: String,
        isLockedInGlossary: Bool,
        isSelectedForClarify: Bool,
        onToggleLock: @escaping () -> Void,
        onToggleClarify: @escaping () -> Void,
        onCopyNote: @escaping () -> Void
    ) {
        self.entry = entry
        self.localeCode = localeCode
        self.isLockedInGlossary = isLockedInGlossary
        self.isSelectedForClarify = isSelectedForClarify
        self.onToggleLock = onToggleLock
        self.onToggleClarify = onToggleClarify
        self.onCopyNote = onCopyNote
    }

    private func l(_ key: String) -> String {
        BilingualJargonDecoderL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        let template = BilingualJargonDecoderL10n.string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }

    private var complexityTint: Color {
        switch entry.complexity {
        case .ambiguous: palette.accentWarning
        case .specialist: palette.accentAi
        case .standard: palette.accentPrimary
        }
    }

    private var complexitySoftTint: Color {
        switch entry.complexity {
        case .ambiguous: palette.accentWarningSoft
        case .specialist: palette.accentAiSoft
        case .standard: palette.accentPrimarySoft
        }
    }

    private var hasClarificationQuestion: Bool {
        let t = entry.clarificationQuestionTarget?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let n = entry.clarificationQuestionNative?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return !t.isEmpty || !n.isEmpty
    }

    package var body: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(
                top: PlumeMetrics.space3,
                leading: PlumeMetrics.space3,
                bottom: PlumeMetrics.space3,
                trailing: PlumeMetrics.space3
            ),
            elevation: .card,
            accentBarColor: complexityTint
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                headerRow
                explanationGrid
                if let disambig = entry.disambiguationNote, !disambig.isEmpty {
                    disambiguationBox(disambig)
                }
                glossaryRuleRow
                if hasClarificationQuestion {
                    clarificationQuestionRow
                }
                footerActions
            }
        }
    }

    private var headerRow: some View {
        HStack(alignment: .center, spacing: PlumeMetrics.space2) {
            Text(entry.term)
                .font(.system(size: 12.5, weight: .bold, design: .monospaced))
                .foregroundStyle(palette.accentPrimary)
                .padding(.horizontal, 8)
                .padding(.vertical, 3.5)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .fill(palette.accentPrimarySoft)
                )
                .textSelection(.enabled)

            Text(entry.expansion)
                .plumeFont(PlumeTypography.cardTitle)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(2)
                .textSelection(.enabled)

            Spacer(minLength: PlumeMetrics.space2)

            badgePill(
                icon: entry.domain.sfSymbol,
                text: entry.domain.localizedTitle(localeCode: localeCode),
                foreground: palette.inkSecondary,
                background: palette.surfaceSubtle
            )

            badgePill(
                icon: entry.complexity.sfSymbol,
                text: entry.complexity.localizedTitle(localeCode: localeCode),
                foreground: complexityTint,
                background: complexitySoftTint
            )

            badgePill(
                icon: nil,
                text: lf("jargon.card.occurrence_count", Int64(entry.occurrenceCount)),
                foreground: palette.inkTertiary,
                background: palette.surfaceSubtle
            )

            badgePill(
                icon: entry.isFromAi ? "sparkles" : "bolt.fill",
                text: l(entry.isFromAi ? "jargon.card.ai_badge" : "jargon.card.local_badge"),
                foreground: entry.isFromAi ? palette.accentAi : palette.accentOtp,
                background: entry.isFromAi ? palette.accentAiSoft : palette.accentOtpSoft
            )
        }
    }

    private var explanationGrid: some View {
        HStack(alignment: .top, spacing: PlumeMetrics.space2) {
            VStack(alignment: .leading, spacing: 3) {
                Text(l("jargon.card.plain_explanation"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkTertiary)
                Text(entry.nativeExplanation)
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkPrimary)
                    .textSelection(.enabled)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(PlumeMetrics.space2)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(palette.surfaceSubtle.opacity(0.65))
            )

            VStack(alignment: .leading, spacing: 3) {
                Text(l("jargon.card.contextual_implication"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.accentPrimary)
                Text(entry.contextualImplication)
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary)
                    .textSelection(.enabled)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(PlumeMetrics.space2)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(palette.accentPrimarySoft.opacity(0.45))
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .strokeBorder(palette.accentPrimary.opacity(0.18), lineWidth: 1)
            )
        }
    }

    private func disambiguationBox(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 7) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(palette.accentWarning)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 2) {
                Text(l("jargon.card.disambiguation"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.accentWarning)
                Text(text)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkPrimary)
                    .textSelection(.enabled)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .fill(palette.accentWarningSoft.opacity(0.6))
        )
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .strokeBorder(palette.accentWarning.opacity(0.25), lineWidth: 1)
        )
    }

    private var glossaryRuleRow: some View {
        HStack(spacing: 8) {
            Image(systemName: "bookmark.circle.fill")
                .font(.system(size: 11.5))
                .foregroundStyle(isLockedInGlossary ? palette.accentSuccess : palette.inkTertiary)
            Text(l("jargon.card.glossary_rule"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
            Text(
                entry.preserveOriginalInGlossary
                    ? "\(entry.term) — \(l("jargon.card.preserve_original"))"
                    : entry.preferredTranslation
            )
            .plumeFont(PlumeTypography.caption)
            .fontWeight(.semibold)
            .foregroundStyle(palette.inkPrimary)
            .lineLimit(1)
            .textSelection(.enabled)
            Spacer()
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .fill(palette.surfaceSubtle.opacity(0.55))
        )
    }

    private var clarificationQuestionRow: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(l("jargon.card.clarify_question"))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.accentAi)
            if let qTarget = entry.clarificationQuestionTarget, !qTarget.isEmpty {
                Text(qTarget)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkPrimary)
                    .textSelection(.enabled)
            }
            if let qNative = entry.clarificationQuestionNative,
               !qNative.isEmpty,
               qNative != entry.clarificationQuestionTarget {
                Text(qNative)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .textSelection(.enabled)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .fill(palette.accentAiSoft.opacity(0.42))
        )
    }

    private var footerActions: some View {
        HStack(spacing: PlumeMetrics.space2) {
            PlumeSubtlePillButton(
                title: l(isLockedInGlossary ? "jargon.action.locked_term" : "jargon.action.lock_term"),
                systemImage: isLockedInGlossary ? "checkmark.seal.fill" : "lock.fill",
                prominentTint: isLockedInGlossary ? palette.accentSuccess : palette.accentPrimary,
                horizontalPadding: 10
            ) {
                onToggleLock()
            }

            if hasClarificationQuestion {
                PlumeSubtlePillButton(
                    title: l(isSelectedForClarify ? "jargon.action.selected_clarify" : "jargon.action.select_clarify"),
                    systemImage: isSelectedForClarify ? "checkmark.circle.fill" : "questionmark.bubble",
                    prominentTint: isSelectedForClarify ? palette.accentAi : nil,
                    horizontalPadding: 10
                ) {
                    onToggleClarify()
                }
            }

            Spacer()

            PlumeSubtlePillButton(
                title: l("jargon.action.copy_note"),
                systemImage: "doc.on.doc",
                horizontalPadding: 9
            ) {
                onCopyNote()
            }
        }
        .padding(.top, 2)
    }

    private func badgePill(icon: String?, text: String, foreground: Color, background: Color) -> some View {
        HStack(spacing: 4) {
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: 9.5, weight: .semibold))
            }
            Text(text)
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
        }
        .foregroundStyle(foreground)
        .padding(.horizontal, 7)
        .padding(.vertical, 2.5)
        .background(Capsule().fill(background))
        .fixedSize()
    }
}

/// Bottom clarification queue tray shown when 1+ terms are selected to ask the sender.
@MainActor
package struct JargonClarificationTrayView: View {
    package let selectedEntries: [DecodedJargonEntry]
    package let localeCode: String
    package let onClear: () -> Void
    package let onDraftReply: () -> Void

    @Environment(\.plumePalette) private var palette

    package init(
        selectedEntries: [DecodedJargonEntry],
        localeCode: String,
        onClear: @escaping () -> Void,
        onDraftReply: @escaping () -> Void
    ) {
        self.selectedEntries = selectedEntries
        self.localeCode = localeCode
        self.onClear = onClear
        self.onDraftReply = onDraftReply
    }

    private func l(_ key: String) -> String {
        BilingualJargonDecoderL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        let template = BilingualJargonDecoderL10n.string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }

    package var body: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: PlumeMetrics.space2) {
                Image(systemName: "questionmark.bubble.fill")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
                Text(l("jargon.clarify.tray_title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                Text(lf("jargon.clarify.selected_count", Int64(selectedEntries.count)))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)

                Spacer()

                PlumeSubtlePillButton(
                    title: l("jargon.clarify.clear_selection"),
                    horizontalPadding: 8
                ) {
                    onClear()
                }

                PlumeSubtlePillButton(
                    title: l("jargon.action.draft_clarification"),
                    systemImage: "square.and.pencil",
                    prominentTint: palette.accentAi,
                    horizontalPadding: 12
                ) {
                    onDraftReply()
                }
            }

            HStack(alignment: .top, spacing: PlumeMetrics.space2) {
                previewColumn(
                    title: l("jargon.clarify.target_preview"),
                    lines: selectedEntries.compactMap { entry in
                        guard let q = entry.clarificationQuestionTarget, !q.isEmpty else { return nil }
                        return "• [\(entry.term)] \(q)"
                    }
                )
                previewColumn(
                    title: l("jargon.clarify.native_preview"),
                    lines: selectedEntries.compactMap { entry in
                        guard let resolved = entry.clarificationQuestionNative ?? entry.clarificationQuestionTarget,
                              !resolved.isEmpty else { return nil }
                        return "• [\(entry.term)] \(resolved)"
                    }
                )
            }
        }
        .padding(.horizontal, PlumeMetrics.space5)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.surfaceCardElevated)
    }

    private func previewColumn(title: String, lines: [String]) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkTertiary)
            Text(lines.joined(separator: "\n"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(3)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(PlumeMetrics.space2)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .fill(palette.surfaceSubtle.opacity(0.75))
        )
    }
}
