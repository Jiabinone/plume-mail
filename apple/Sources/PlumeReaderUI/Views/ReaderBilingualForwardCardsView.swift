import PlumeAppCore
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// Executive BLUF headline, suggested forward subject, grounded takeaways,
/// and Decision/Ask owner + deadline banner.
@MainActor
package struct BilingualForwardExecutiveCard: View {
    package let report: ReaderBilingualForwardReport
    package let localeCode: String

    @Environment(\.plumePalette) private var palette

    package init(report: ReaderBilingualForwardReport, localeCode: String) {
        self.report = report
        self.localeCode = localeCode
    }

    private func l(_ key: String) -> String {
        ReaderBilingualForwardL10n.string(key, localeCode: localeCode)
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
            elevation: .card,
            accentBarColor: palette.accentAi
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                HStack(spacing: 6) {
                    Image(systemName: report.intent.sfSymbol)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(palette.accentAi)
                    Text(l("bilingual_forward.card.exec_title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                    Spacer()
                    pillTag(
                        icon: report.audience.sfSymbol,
                        text: report.audience.localizedTitle(localeCode: localeCode),
                        fg: palette.accentPrimary,
                        bg: palette.accentPrimarySoft
                    )
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(l("bilingual_forward.card.subject_label"))
                        .plumeFont(PlumeTypography.sectionHeader)
                        .foregroundStyle(palette.inkTertiary)
                    Text(report.suggestedSubject)
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                        .textSelection(.enabled)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 6)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                .fill(palette.surfaceSubtle.opacity(0.7))
                        )
                }

                Text(report.blufHeadline)
                    .plumeFont(PlumeTypography.body)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                    .textSelection(.enabled)

                VStack(alignment: .leading, spacing: 6) {
                    Text(l("bilingual_forward.card.takeaways_title"))
                        .plumeFont(PlumeTypography.sectionHeader)
                        .foregroundStyle(palette.inkTertiary)

                    ForEach(Array(report.executiveTakeaways.enumerated()), id: \.offset) { idx, item in
                        HStack(alignment: .top, spacing: 8) {
                            Text("\(idx + 1)")
                                .font(.system(size: 10.5, weight: .bold, design: .rounded).monospacedDigit())
                                .foregroundStyle(palette.accentAi)
                                .frame(width: 18, height: 18)
                                .background(Circle().fill(palette.accentAiSoft))
                            Text(item)
                                .plumeFont(PlumeTypography.callout)
                                .foregroundStyle(palette.inkPrimary)
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(palette.accentSuccess)
                        Text(l("bilingual_forward.card.decision_ask"))
                            .plumeFont(PlumeTypography.sectionHeader)
                            .foregroundStyle(palette.accentSuccess)
                    }

                    Text(report.decisionOrAsk.askSummary)
                        .plumeFont(PlumeTypography.callout)
                        .foregroundStyle(palette.inkPrimary)
                        .textSelection(.enabled)

                    PlumeFlowLayout(horizontalSpacing: 8, verticalSpacing: 6) {
                        pillTag(
                            icon: "person.fill",
                            text: "\(l("bilingual_forward.card.owner_label")): \(report.decisionOrAsk.suggestedOwner)",
                            fg: palette.inkPrimary,
                            bg: palette.surfaceSubtle
                        )
                        pillTag(
                            icon: "calendar",
                            text: "\(l("bilingual_forward.card.deadline_label")): \(report.decisionOrAsk.deadline)",
                            fg: palette.accentWarning,
                            bg: palette.accentWarningSoft
                        )
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .fill(palette.accentSuccessSoft.opacity(0.45))
                )
                .overlay(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .strokeBorder(palette.accentSuccess.opacity(0.28), lineWidth: 1)
                )
            }
        }
    }

    private func pillTag(icon: String, text: String, fg: Color, bg: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .semibold))
            Text(text)
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.medium)
                .lineLimit(1)
        }
        .foregroundStyle(fg)
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(Capsule().fill(bg))
    }
}

/// Deterministic Fact & Number Guard verification badge strip with expandable token audit pills.
@MainActor
package struct BilingualForwardFactGuardStrip: View {
    package let factGuard: ForwardFactGuardReport
    package let localeCode: String

    @Environment(\.plumePalette) private var palette
    @State private var showDetails: Bool = false

    package init(factGuard: ForwardFactGuardReport, localeCode: String) {
        self.factGuard = factGuard
        self.localeCode = localeCode
    }

    private func l(_ key: String) -> String {
        ReaderBilingualForwardL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        let template = ReaderBilingualForwardL10n.string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }

    private var summaryText: String {
        if factGuard.totalCount == 0 {
            return l("bilingual_forward.card.fact_guard_none")
        }
        if factGuard.isClean {
            return lf("bilingual_forward.card.fact_guard_clean", Int64(factGuard.totalCount))
        }
        return lf(
            "bilingual_forward.card.fact_guard_partial",
            Int64(factGuard.preservedCount),
            Int64(factGuard.totalCount),
            Int64(factGuard.missingItems.count)
        )
    }

    private var statusColor: Color {
        if factGuard.totalCount == 0 { return palette.inkSecondary }
        return factGuard.isClean ? palette.accentSuccess : palette.accentWarning
    }

    private var statusBg: Color {
        if factGuard.totalCount == 0 { return palette.surfaceSubtle }
        return factGuard.isClean ? palette.accentSuccessSoft.opacity(0.65) : palette.accentWarningSoft.opacity(0.65)
    }

    package var body: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(
                top: PlumeMetrics.space2,
                leading: PlumeMetrics.space3,
                bottom: PlumeMetrics.space2,
                trailing: PlumeMetrics.space3
            ),
            elevation: .flat,
            accentBarColor: statusColor
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                HStack(spacing: 8) {
                    Image(systemName: factGuard.isClean ? "checkmark.shield.fill" : "exclamationmark.shield.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(statusColor)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(l("bilingual_forward.card.fact_guard_title"))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.inkPrimary)
                        Text(summaryText)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                    }
                    Spacer()
                    if !factGuard.items.isEmpty {
                        Button {
                            showDetails.toggle()
                        } label: {
                            HStack(spacing: 4) {
                                Text(l("bilingual_forward.card.fact_guard_show_details"))
                                    .plumeFont(PlumeTypography.timestamp)
                                    .fontWeight(.medium)
                                Image(systemName: showDetails ? "chevron.up" : "chevron.down")
                                    .font(.system(size: 9, weight: .semibold))
                            }
                            .foregroundStyle(statusColor)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(statusBg))
                        }
                        .buttonStyle(PlumePressButtonStyle())
                    }
                }

                if showDetails && !factGuard.items.isEmpty {
                    PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                        ForEach(factGuard.items) { item in
                            HStack(spacing: 4) {
                                Image(systemName: item.preserved ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                                    .font(.system(size: 10))
                                Text("\(item.kind.localizedTitle(localeCode: localeCode)): \(item.token)")
                                    .plumeFont(PlumeTypography.timestamp)
                            }
                            .foregroundStyle(item.preserved ? palette.accentSuccess : palette.accentWarning)
                            .padding(.horizontal, 7.5)
                            .padding(.vertical, 3)
                            .background(
                                Capsule().fill(
                                    (item.preserved ? palette.accentSuccessSoft : palette.accentWarningSoft).opacity(0.65)
                                )
                            )
                        }
                    }
                }
            }
        }
    }
}

/// Bilingual excerpt comparison cards showing source quotes paired with target-language translations.
@MainActor
package struct BilingualForwardExcerptsCard: View {
    package let excerpts: [ForwardBilingualExcerpt]
    package let localeCode: String

    @Environment(\.plumePalette) private var palette

    package init(excerpts: [ForwardBilingualExcerpt], localeCode: String) {
        self.excerpts = excerpts
        self.localeCode = localeCode
    }

    private func l(_ key: String) -> String {
        ReaderBilingualForwardL10n.string(key, localeCode: localeCode)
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
            elevation: .card,
            accentBarColor: palette.accentPrimary
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(l("bilingual_forward.card.excerpts_title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                    Text(l("bilingual_forward.card.excerpts_subtitle"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                }

                ForEach(excerpts) { item in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(item.rationaleTag)
                                .plumeFont(PlumeTypography.timestamp)
                                .fontWeight(.semibold)
                                .foregroundStyle(palette.accentPrimary)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(palette.accentPrimarySoft))
                            Spacer()
                        }

                        HStack(alignment: .top, spacing: PlumeMetrics.space2) {
                            quoteBox(
                                label: l("bilingual_forward.card.excerpt_original"),
                                text: "“\(item.sourceQuote)”",
                                accent: palette.inkSecondary,
                                fill: palette.surfaceSubtle.opacity(0.6)
                            )
                            quoteBox(
                                label: l("bilingual_forward.card.excerpt_translated"),
                                text: item.translatedQuote,
                                accent: palette.accentAi,
                                fill: palette.accentAiSoft.opacity(0.35)
                            )
                        }
                    }
                    .padding(9)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(palette.surfaceCardElevated.opacity(0.55))
                    )
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .strokeBorder(palette.borderSubtle, lineWidth: 1)
                    )
                }
            }
        }
    }

    private func quoteBox(label: String, text: String, accent: Color, fill: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(accent)
            Text(text)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkPrimary)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(fill))
    }
}

/// Risk callouts and preserved glossary footnotes card.
@MainActor
package struct BilingualForwardRisksGlossaryCard: View {
    package let risks: [ForwardRiskCallout]
    package let glossary: [ForwardGlossaryFootnote]
    package let localeCode: String

    @Environment(\.plumePalette) private var palette

    package init(
        risks: [ForwardRiskCallout],
        glossary: [ForwardGlossaryFootnote],
        localeCode: String
    ) {
        self.risks = risks
        self.glossary = glossary
        self.localeCode = localeCode
    }

    private func l(_ key: String) -> String {
        ReaderBilingualForwardL10n.string(key, localeCode: localeCode)
    }

    private func color(for severity: ForwardRiskSeverity) -> Color {
        switch severity {
        case .high: palette.accentDanger
        case .medium: palette.accentWarning
        case .info: palette.accentPrimary
        }
    }

    private func softColor(for severity: ForwardRiskSeverity) -> Color {
        switch severity {
        case .high: palette.accentDangerSoft
        case .medium: palette.accentWarningSoft
        case .info: palette.accentPrimarySoft
        }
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
            elevation: .card,
            accentBarColor: palette.accentWarning
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                Text(l("bilingual_forward.card.risks_glossary_title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)

                if !risks.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(l("bilingual_forward.card.risks_section"))
                            .plumeFont(PlumeTypography.sectionHeader)
                            .foregroundStyle(palette.inkTertiary)

                        ForEach(risks) { risk in
                            let tint = color(for: risk.severity)
                            HStack(alignment: .top, spacing: 8) {
                                Image(systemName: risk.severity.sfSymbol)
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(tint)
                                    .padding(.top, 2)
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Text(risk.severity.localizedTitle(localeCode: localeCode))
                                            .plumeFont(PlumeTypography.timestamp)
                                            .fontWeight(.semibold)
                                            .foregroundStyle(tint)
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 1.5)
                                            .background(Capsule().fill(softColor(for: risk.severity)))
                                        Text(risk.title)
                                            .plumeFont(PlumeTypography.callout)
                                            .fontWeight(.semibold)
                                            .foregroundStyle(palette.inkPrimary)
                                    }
                                    Text(risk.detail)
                                        .plumeFont(PlumeTypography.caption)
                                        .foregroundStyle(palette.inkSecondary)
                                        .textSelection(.enabled)
                                }
                            }
                            .padding(8)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(
                                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                    .fill(softColor(for: risk.severity).opacity(0.35))
                            )
                        }
                    }
                }

                if !glossary.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(l("bilingual_forward.card.glossary_section"))
                            .plumeFont(PlumeTypography.sectionHeader)
                            .foregroundStyle(palette.inkTertiary)

                        PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                            ForEach(glossary) { term in
                                HStack(spacing: 5) {
                                    Text(term.sourceTerm)
                                        .fontWeight(.semibold)
                                        .foregroundStyle(palette.inkPrimary)
                                    Text("→")
                                        .foregroundStyle(palette.inkTertiary)
                                    Text(term.targetTerm)
                                        .foregroundStyle(palette.accentAi)
                                    if !term.note.isEmpty {
                                        Text("· \(term.note)")
                                            .foregroundStyle(palette.inkSecondary)
                                    }
                                }
                                .plumeFont(PlumeTypography.caption)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(
                                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                        .fill(palette.surfaceSubtle)
                                )
                                .overlay(
                                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                        .strokeBorder(palette.borderSubtle, lineWidth: 1)
                                )
                            }
                        }
                    }
                }
            }
        }
    }
}

/// Live assembled forward email preview with inclusion toggles.
@MainActor
package struct BilingualForwardPreviewCard: View {
    @Binding package var options: ForwardAssemblyOptions
    package let assembledBody: String
    package let hasExcerpts: Bool
    package let hasGlossary: Bool
    package let localeCode: String

    @Environment(\.plumePalette) private var palette

    package init(
        options: Binding<ForwardAssemblyOptions>,
        assembledBody: String,
        hasExcerpts: Bool,
        hasGlossary: Bool,
        localeCode: String
    ) {
        self._options = options
        self.assembledBody = assembledBody
        self.hasExcerpts = hasExcerpts
        self.hasGlossary = hasGlossary
        self.localeCode = localeCode
    }

    private func l(_ key: String) -> String {
        ReaderBilingualForwardL10n.string(key, localeCode: localeCode)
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
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(l("bilingual_forward.card.preview_title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                    Text(l("bilingual_forward.card.preview_subtitle"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                }

                PlumeFlowLayout(horizontalSpacing: 12, verticalSpacing: 6) {
                    if hasExcerpts {
                        Toggle(l("bilingual_forward.toggle.excerpts"), isOn: $options.includeBilingualExcerpts)
                            .toggleStyle(.checkbox)
                    }
                    if hasGlossary {
                        Toggle(l("bilingual_forward.toggle.glossary"), isOn: $options.includeGlossaryFootnotes)
                            .toggleStyle(.checkbox)
                    }
                    Toggle(l("bilingual_forward.toggle.original"), isOn: $options.appendOriginalMessage)
                        .toggleStyle(.checkbox)
                }
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkPrimary)

                Text(assembledBody)
                    .font(.system(size: 12, weight: .regular, design: .monospaced))
                    .foregroundStyle(palette.inkPrimary)
                    .textSelection(.enabled)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(palette.surfaceSubtle.opacity(0.65))
                    )
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .strokeBorder(palette.borderSubtle, lineWidth: 1)
                    )
            }
        }
    }
}
