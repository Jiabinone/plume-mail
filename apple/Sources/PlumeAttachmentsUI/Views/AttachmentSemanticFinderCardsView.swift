import PlumeAppCore
import PlumeAttachmentsKit
import PlumeModels
import SwiftUI

// MARK: - Grounded Bilingual Answer Card

/// Atelier summary card displaying the grounded multi-file answer, cross-language
/// expanded concept chips, coverage KPIs, and one-click Markdown brief copy.
package struct AttachmentSemanticAnswerCardView: View {
    package let report: AttachmentSemanticSearchReport
    package let localeCode: String
    package let isAiLoading: Bool
    package let isDemoActive: Bool
    package let onCopyBrief: () -> Void

    @Environment(\.plumePalette) private var palette

    package init(
        report: AttachmentSemanticSearchReport,
        localeCode: String,
        isAiLoading: Bool,
        isDemoActive: Bool,
        onCopyBrief: @escaping () -> Void
    ) {
        self.report = report
        self.localeCode = localeCode
        self.isAiLoading = isAiLoading
        self.isDemoActive = isDemoActive
        self.onCopyBrief = onCopyBrief
    }

    package var body: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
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
                headerRow
                answerBodyBox
                if !report.expandedTerms.isEmpty {
                    expandedTermsStrip
                }
                kpiFooterRow
            }
        }
    }

    private var headerRow: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Text(l("semfinder.answer.heading"))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkTertiary)
                .textCase(.uppercase)

            sourceStatusBadge

            let queryLangName = AttachmentSemanticFinderEngine.languageDisplayName(
                report.detectedQueryLanguage,
                localeCode: localeCode
            )
            pillBadge(
                lf("semfinder.answer.detected_lang", queryLangName),
                fg: palette.inkSecondary,
                bg: palette.surfaceSubtle
            )

            Spacer(minLength: PlumeMetrics.space2)

            if isAiLoading {
                HStack(spacing: 5) {
                    ProgressView().controlSize(.mini)
                    Text(l("semfinder.answer.upgrading"))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.accentAi)
                }
            }

            Button(action: onCopyBrief) {
                Label(l("semfinder.answer.copy_brief"), systemImage: "doc.on.doc")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .fixedSize(horizontal: true, vertical: false)
        }
    }

    @ViewBuilder
    private var sourceStatusBadge: some View {
        if report.isAiEnriched {
            let badgeText = isDemoActive ? l("semfinder.studio.demo_badge") : l("semfinder.studio.live_badge")
            pillBadge(badgeText, fg: palette.accentAi, bg: palette.accentAiSoft)
        } else {
            pillBadge(l("semfinder.studio.local_badge"), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
        }
    }

    private var answerBodyBox: some View {
        Text(report.directBilingualAnswer)
            .plumeFont(PlumeTypography.callout)
            .foregroundStyle(palette.inkPrimary)
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(PlumeMetrics.space3)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).fill(palette.surfaceSubtle))
    }

    private var expandedTermsStrip: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(l("semfinder.answer.expanded_terms"))
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkTertiary)

            AttachmentFlowLayout(horizontalSpacing: 5, verticalSpacing: 5) {
                ForEach(report.expandedTerms, id: \.self) { term in
                    Text(term)
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.accentPrimary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(palette.accentPrimarySoft))
                }
            }
        }
    }

    private var kpiFooterRow: some View {
        HStack(spacing: PlumeMetrics.space2) {
            pillBadge(
                lf("semfinder.answer.scanned_kpi", Int64(report.scannedCount)),
                fg: palette.inkSecondary,
                bg: palette.surfaceSubtle
            )
            pillBadge(
                lf("semfinder.answer.indexed_kpi", Int64(report.indexedCount)),
                fg: palette.accentSuccess,
                bg: palette.accentSuccessSoft
            )
            pillBadge(
                lf("semfinder.answer.matches_kpi", Int64(report.matches.count)),
                fg: palette.accentAi,
                bg: palette.accentAiSoft
            )
            Spacer(minLength: 0)
        }
    }

    private func pillBadge(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .plumeFont(PlumeTypography.timestamp)
            .fontWeight(.semibold)
            .foregroundStyle(fg)
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(Capsule().fill(bg))
            .fixedSize(horizontal: true, vertical: false)
    }

    private func l(_ key: String) -> String {
        AttachmentSemanticFinderL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        String(format: l(key), locale: Locale(identifier: localeCode), arguments: args)
    }
}

// MARK: - Cited Attachment Evidence Card

/// Evidence card for a single matched attachment showing citation index `[#N]`,
/// relevance score bar, bilingual match reason, stacked Original vs Translated excerpts,
/// extracted fact badges, and a `Select in Hub` navigation action.
package struct AttachmentSemanticMatchCardView: View {
    package let match: AttachmentSemanticMatch
    package let localeCode: String
    package let canSelectInHub: Bool
    package let onSelectInHub: () -> Void
    package let onCopyExcerpt: () -> Void

    @Environment(\.plumePalette) private var palette

    package init(
        match: AttachmentSemanticMatch,
        localeCode: String,
        canSelectInHub: Bool,
        onSelectInHub: @escaping () -> Void,
        onCopyExcerpt: @escaping () -> Void
    ) {
        self.match = match
        self.localeCode = localeCode
        self.canSelectInHub = canSelectInHub
        self.onSelectInHub = onSelectInHub
        self.onCopyExcerpt = onCopyExcerpt
    }

    private var relevanceTint: Color {
        if match.relevanceScore >= 80 { return palette.accentSuccess }
        if match.relevanceScore >= 55 { return palette.accentPrimary }
        return palette.inkSecondary
    }

    private var relevanceSoftBg: Color {
        if match.relevanceScore >= 80 { return palette.accentSuccessSoft }
        if match.relevanceScore >= 55 { return palette.accentPrimarySoft }
        return palette.surfaceSubtle
    }

    package var body: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(
                top: PlumeMetrics.space3,
                leading: PlumeMetrics.space4,
                bottom: PlumeMetrics.space3,
                trailing: PlumeMetrics.space4
            ),
            elevation: .card
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                headerRow
                reasonBanner
                excerptComparisonBlock
                if !match.factBadges.isEmpty {
                    factBadgeStrip
                }
                footerActions
            }
        }
    }

    private var headerRow: some View {
        HStack(alignment: .center, spacing: PlumeMetrics.space2) {
            Text("#\(match.citationIndex)")
                .plumeFont(PlumeTypography.badgeCount)
                .foregroundStyle(palette.inkOnAccent)
                .padding(.horizontal, 7)
                .padding(.vertical, 2.5)
                .background(Capsule().fill(palette.accentAi))
                .fixedSize(horizontal: true, vertical: false)

            Image(systemName: match.category.systemImage)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.accentPrimary)

            VStack(alignment: .leading, spacing: 1) {
                Text(match.filename)
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Text(match.senderDisplay)
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            let docLang = AttachmentSemanticFinderEngine.languageDisplayName(
                match.detectedDocLanguage,
                localeCode: localeCode
            )
            Text(docLang)
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .foregroundStyle(palette.accentPrimary)
                .padding(.horizontal, 7)
                .padding(.vertical, 2.5)
                .background(Capsule().fill(palette.accentPrimarySoft))
                .fixedSize(horizontal: true, vertical: false)

            Text(match.isFromAi ? l("semfinder.match.ai_badge") : l("semfinder.match.local_badge"))
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .foregroundStyle(match.isFromAi ? palette.accentAi : palette.inkSecondary)
                .padding(.horizontal, 7)
                .padding(.vertical, 2.5)
                .background(Capsule().fill(match.isFromAi ? palette.accentAiSoft : palette.surfaceSubtle))
                .fixedSize(horizontal: true, vertical: false)

            HStack(spacing: 5) {
                Text(lf("semfinder.match.relevance", Int64(match.relevanceScore)))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(relevanceTint)
                    .fixedSize(horizontal: true, vertical: false)

                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule().fill(palette.surfaceSubtle)
                        Capsule()
                            .fill(relevanceTint)
                            .frame(width: max(4, proxy.size.width * CGFloat(match.relevanceScore) / 100.0))
                    }
                }
                .frame(width: 44, height: 5)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(relevanceSoftBg))
        }
    }

    private var reasonBanner: some View {
        HStack(spacing: 6) {
            Text(l("semfinder.match.reason"))
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkTertiary)
            Text(match.matchReasonBilingual)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(2)
        }
    }

    private var excerptComparisonBlock: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            VStack(alignment: .leading, spacing: 3) {
                Text(l("semfinder.match.original_excerpt"))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkTertiary)
                Text(match.originalExcerpt)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .textSelection(.enabled)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(PlumeMetrics.space2 + 2)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.surfaceSubtle))

            VStack(alignment: .leading, spacing: 3) {
                Text(l("semfinder.match.translated_evidence"))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.accentAi)
                Text(match.translatedEvidenceExcerpt)
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkPrimary)
                    .textSelection(.enabled)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(PlumeMetrics.space2 + 2)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft.opacity(0.6)))
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(0.22), lineWidth: 1)
            )
        }
    }

    private var factBadgeStrip: some View {
        AttachmentFlowLayout(horizontalSpacing: 5, verticalSpacing: 5) {
            Text(l("semfinder.match.facts_heading"))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)
                .padding(.vertical, 2)

            ForEach(match.factBadges, id: \.self) { fact in
                Text(fact)
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2.5)
                    .background(Capsule().fill(palette.surfaceSubtle))
                    .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
        }
    }

    private var footerActions: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Spacer(minLength: 0)

            Button(action: onCopyExcerpt) {
                Label(l("semfinder.match.copy_excerpt"), systemImage: "doc.on.doc")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))

            if canSelectInHub {
                Button(action: onSelectInHub) {
                    Label(l("semfinder.match.select_in_hub"), systemImage: "arrow.up.right.square")
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            }
        }
    }

    private func l(_ key: String) -> String {
        AttachmentSemanticFinderL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        String(format: l(key), locale: Locale(identifier: localeCode), arguments: args)
    }
}
