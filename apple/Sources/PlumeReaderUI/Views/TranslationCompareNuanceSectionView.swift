import PlumeAppCore
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// Cultural Subtext, Ambiguity Hotspots & One-Click Glossary Term-Lock section
/// inside `TranslationCompareStudioSheetView`.
package struct TranslationCompareNuanceSectionView: View {
    package let report: TranslationCompareReport
    package let localeCode: String
    package let lockedTermKeys: Set<String>
    package let onLockTerm: (TranslationCandidateTerm) -> Void
    package let onApplyAndRetranslate: () -> Void

    @Environment(\.plumePalette) private var palette
    @State private var glossaryStore = TranslationGlossaryStore.shared

    package init(
        report: TranslationCompareReport,
        localeCode: String,
        lockedTermKeys: Set<String>,
        onLockTerm: @escaping (TranslationCandidateTerm) -> Void,
        onApplyAndRetranslate: @escaping () -> Void
    ) {
        self.report = report
        self.localeCode = localeCode
        self.lockedTermKeys = lockedTermKeys
        self.onLockTerm = onLockTerm
        self.onApplyAndRetranslate = onApplyAndRetranslate
    }

    private func l(_ key: String) -> String {
        TranslationCompareL10n.string(key, localeCode: localeCode)
    }

    private func isTermLocked(_ term: TranslationCandidateTerm) -> Bool {
        let key = term.sourceTerm.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if lockedTermKeys.contains(key) { return true }
        return glossaryStore.entries.contains {
            $0.source.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == key
        }
    }

    private func severityColors(_ severity: TranslationNuanceSeverity) -> (fg: Color, bg: Color) {
        switch severity {
        case .info:
            return (palette.accentPrimary, palette.accentPrimarySoft)
        case .caution:
            return (palette.accentWarning, palette.accentWarningSoft)
        case .critical:
            return (palette.accentDanger, palette.accentDangerSoft)
        }
    }

    package var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space4) {
                toneAndSubtextGrid
                nuanceHotspotsSection
                candidateTermsSection
            }
            .padding(PlumeMetrics.space4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Tone Readout & Cultural Subtext

    private var toneAndSubtextGrid: some View {
        HStack(alignment: .top, spacing: PlumeMetrics.space3) {
            PlumeGlassCard(
                cornerRadius: PlumeMetrics.radiusMd,
                padding: EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 14),
                elevation: .card,
                accentBarColor: palette.accentPrimary
            ) {
                VStack(alignment: .leading, spacing: 6) {
                    Label(l("compare.nuance.tone_readout"), systemImage: "waveform.path.ecg")
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.accentPrimary)
                    Text(report.toneReadout)
                        .plumeFont(PlumeTypography.body)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.inkPrimary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .frame(maxWidth: 280)

            PlumeGlassCard(
                cornerRadius: PlumeMetrics.radiusMd,
                padding: EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 14),
                elevation: .card,
                accentBarColor: palette.accentAi,
                tint: palette.accentAi
            ) {
                VStack(alignment: .leading, spacing: 6) {
                    Label(l("compare.nuance.subtext_title"), systemImage: "sparkles")
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.accentAi)
                    Text(report.culturalSubtextSummary)
                        .plumeFont(PlumeTypography.body)
                        .foregroundStyle(palette.inkPrimary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: - Ambiguity & Pragmatic Hotspots

    private var nuanceHotspotsSection: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
            Text(l("compare.nuance.hotspots_title"))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkSecondary)

            if report.nuanceNotes.isEmpty {
                PlumeGlassCard(cornerRadius: PlumeMetrics.radiusMd, elevation: .flat) {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.seal.fill")
                            .foregroundStyle(palette.accentSuccess)
                        Text(l("compare.nuance.empty_notes"))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                        Spacer()
                    }
                }
            } else {
                VStack(spacing: PlumeMetrics.space2) {
                    ForEach(report.nuanceNotes) { note in
                        nuanceNoteCard(note)
                    }
                }
            }
        }
    }

    private func nuanceNoteCard(_ note: TranslationNuanceNote) -> some View {
        let colors = severityColors(note.severity)
        return PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 11, leading: 14, bottom: 11, trailing: 14),
            elevation: .card,
            accentBarColor: colors.fg
        ) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    HStack(spacing: 4) {
                        Image(systemName: note.severity.systemImage)
                            .font(.system(size: 10.5, weight: .semibold))
                        Text(note.severity.localizedTitle(localeCode: localeCode))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.semibold)
                    }
                    .foregroundStyle(colors.fg)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(colors.bg))

                    Text("“\(note.sourcePhrase)”")
                        .font(.system(size: 12.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(palette.inkPrimary)
                        .textSelection(.enabled)
                        .lineLimit(2)

                    Spacer()
                }

                HStack(alignment: .top, spacing: PlumeMetrics.space3) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(l("compare.nuance.literal_label"))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.inkTertiary)
                        Text(note.literalMeaning)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                            .textSelection(.enabled)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    VStack(alignment: .leading, spacing: 3) {
                        Text(l("compare.nuance.intent_label"))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.accentAi)
                        Text(note.pragmaticIntent)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkPrimary)
                            .textSelection(.enabled)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                HStack(spacing: 6) {
                    Image(systemName: "lightbulb.fill")
                        .font(.system(size: 10.5))
                        .foregroundStyle(palette.accentPrimary)
                    Text("\(l("compare.nuance.advice_label")): \(note.advice)")
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .textSelection(.enabled)
                }
                .padding(.top, 2)
            }
        }
    }

    // MARK: - Candidate Terms & One-Click Lock

    private var candidateTermsSection: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(l("compare.terms.title"))
                        .plumeFont(PlumeTypography.sectionHeader)
                        .foregroundStyle(palette.inkSecondary)
                    Text(l("compare.terms.subtitle"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkTertiary)
                }

                Spacer()

                if !lockedTermKeys.isEmpty || glossaryStore.enabledCount > 0 {
                    PlumeSubtlePillButton(
                        title: l("compare.terms.retranslate_btn"),
                        systemImage: "arrow.triangle.2.circlepath",
                        prominentTint: palette.accentPrimary,
                        horizontalPadding: 11
                    ) {
                        onApplyAndRetranslate()
                    }
                }
            }

            if report.candidateTerms.isEmpty {
                PlumeGlassCard(cornerRadius: PlumeMetrics.radiusMd, elevation: .flat) {
                    HStack(spacing: 8) {
                        Image(systemName: "character.book.closed")
                            .foregroundStyle(palette.inkTertiary)
                        Text(l("compare.terms.empty"))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                        Spacer()
                    }
                }
            } else {
                VStack(spacing: PlumeMetrics.space2) {
                    ForEach(report.candidateTerms) { term in
                        candidateTermRow(term)
                    }
                }
            }
        }
    }

    private func candidateTermRow(_ term: TranslationCandidateTerm) -> some View {
        let locked = isTermLocked(term)
        return PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12),
            elevation: .flat
        ) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(term.sourceTerm)
                            .font(.system(size: 12, weight: .semibold, design: .monospaced))
                            .foregroundStyle(palette.inkPrimary)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2.5)
                            .background(
                                PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                                    .fill(palette.surfaceSubtle)
                            )

                        Image(systemName: "arrow.right")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(palette.inkTertiary)

                        if term.preserveOriginal || term.suggestedTarget.isEmpty {
                            Text(l("compare.terms.keep_original"))
                                .plumeFont(PlumeTypography.timestamp)
                                .fontWeight(.medium)
                                .foregroundStyle(palette.accentPrimary)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2.5)
                                .background(Capsule().fill(palette.accentPrimarySoft))
                        } else {
                            Text(term.suggestedTarget)
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(.semibold)
                                .foregroundStyle(palette.inkPrimary)
                        }
                    }

                    if !term.reason.isEmpty {
                        Text(term.reason)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                    }
                }

                Spacer()

                PlumeSubtlePillButton(
                    title: locked ? l("compare.terms.locked") : l("compare.terms.lock"),
                    systemImage: locked ? "checkmark.circle.fill" : "lock.fill",
                    prominentTint: locked ? nil : palette.accentAi,
                    horizontalPadding: 10,
                    isDisabled: locked
                ) {
                    onLockTerm(term)
                }
            }
        }
    }
}
