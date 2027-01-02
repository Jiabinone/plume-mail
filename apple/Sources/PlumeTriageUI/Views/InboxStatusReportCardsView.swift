import PlumeAppCore
import PlumeModels
import PlumeTriageKit
import SwiftUI

// MARK: - Executive Headline & KPI Card

package struct StatusReportHeadlineCard: View {
    package let report: InboxStatusReportResult
    package let stats: StatusReportScopeStats
    package let localeCode: String

    @Environment(\.plumePalette) private var palette

    package init(
        report: InboxStatusReportResult,
        stats: StatusReportScopeStats,
        localeCode: String
    ) {
        self.report = report
        self.stats = stats
        self.localeCode = localeCode
    }

    private func l(_ key: String) -> String {
        InboxStatusReportL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        let resolved = InboxStatusReportL10n.resolvedLocaleCode(from: localeCode)
        let locale = Locale(identifier: resolved == "zh-Hans" ? "zh_Hans" : "en")
        return String(format: l(key), locale: locale, arguments: args)
    }

    package var body: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            elevation: .card,
            accentBarColor: palette.accentPrimary
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                HStack(alignment: .top, spacing: PlumeMetrics.space2) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(report.reportTitle)
                            .plumeFont(PlumeTypography.cardTitle)
                            .foregroundStyle(palette.inkPrimary)
                            .fixedSize(horizontal: false, vertical: true)

                        Text(report.reportSubtitle)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Spacer(minLength: 8)

                    Text(report.template.localizedTitle(localeCode: localeCode))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.accentPrimary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                                .fill(palette.accentPrimarySoft)
                        )
                        .fixedSize()
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(l("status_report.card.exec_summary"))
                        .plumeFont(PlumeTypography.sectionHeader)
                        .foregroundStyle(palette.inkTertiary)

                    Text(report.executiveSummary)
                        .plumeFont(PlumeTypography.callout)
                        .foregroundStyle(palette.inkPrimary)
                        .fixedSize(horizontal: false, vertical: true)

                    if report.outputMode == .bilingualParallel,
                       !report.executiveSummarySecondary.isEmpty {
                        Text(report.executiveSummarySecondary)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 2)
                    }
                }

                PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                    kpiPill(
                        lf("status_report.kpi.messages", Int64(stats.messageCount)),
                        systemImage: "envelope",
                        fg: palette.inkPrimary,
                        bg: palette.surfaceSubtle
                    )
                    kpiPill(
                        lf("status_report.kpi.senders", Int64(stats.uniqueSenderCount)),
                        systemImage: "person.2",
                        fg: palette.inkSecondary,
                        bg: palette.surfaceSubtle
                    )
                    if stats.needsReplyCount > 0 {
                        kpiPill(
                            lf("status_report.kpi.needs_reply", Int64(stats.needsReplyCount)),
                            systemImage: "arrowshape.turn.up.left",
                            fg: palette.accentWarning,
                            bg: palette.accentWarningSoft
                        )
                    }
                    if stats.starredCount > 0 {
                        kpiPill(
                            lf("status_report.kpi.starred", Int64(stats.starredCount)),
                            systemImage: "star.fill",
                            fg: palette.accentStar,
                            bg: palette.accentStarSoft
                        )
                    }
                    if !stats.scriptTags.isEmpty {
                        kpiPill(
                            lf("status_report.kpi.languages", stats.scriptTags.joined(separator: " · ")),
                            systemImage: "globe",
                            fg: palette.accentAi,
                            bg: palette.accentAiSoft
                        )
                    }
                }
            }
        }
    }

    private func kpiPill(
        _ text: String,
        systemImage: String,
        fg: Color,
        bg: Color
    ) -> some View {
        HStack(spacing: 4) {
            Image(systemName: systemImage)
                .font(.system(size: 9.5, weight: .semibold))
            Text(text)
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.medium)
        }
        .foregroundStyle(fg)
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(bg))
        .fixedSize()
    }
}

// MARK: - Section Card with Include Toggle & Citation Pills

package struct StatusReportSectionCard: View {
    package let section: StatusReportSection
    package let template: StatusReportTemplate
    package let outputMode: StatusReportOutputMode
    package let citationsByTag: [String: StatusReportCitation]
    package let isIncluded: Bool
    package let localeCode: String
    package let onToggleIncluded: () -> Void
    package let onSelectCitation: (StatusReportCitation) -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    package init(
        section: StatusReportSection,
        template: StatusReportTemplate,
        outputMode: StatusReportOutputMode,
        citationsByTag: [String: StatusReportCitation],
        isIncluded: Bool,
        localeCode: String,
        onToggleIncluded: @escaping () -> Void,
        onSelectCitation: @escaping (StatusReportCitation) -> Void
    ) {
        self.section = section
        self.template = template
        self.outputMode = outputMode
        self.citationsByTag = citationsByTag
        self.isIncluded = isIncluded
        self.localeCode = localeCode
        self.onToggleIncluded = onToggleIncluded
        self.onSelectCitation = onSelectCitation
    }

    private func l(_ key: String) -> String {
        InboxStatusReportL10n.string(key, localeCode: localeCode)
    }

    private var toneColor: Color {
        switch section.kind.accentTone {
        case .success: palette.accentSuccess
        case .primary: palette.accentPrimary
        case .danger: palette.accentDanger
        case .ai: palette.accentAi
        case .warning: palette.accentWarning
        }
    }

    private var toneSoftColor: Color {
        switch section.kind.accentTone {
        case .success: palette.accentSuccessSoft
        case .primary: palette.accentPrimarySoft
        case .danger: palette.accentDangerSoft
        case .ai: palette.accentAiSoft
        case .warning: palette.accentWarningSoft
        }
    }

    package var body: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            elevation: .flat,
            accentBarColor: isIncluded ? toneColor : palette.borderSubtle
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                HStack(spacing: PlumeMetrics.space2) {
                    Image(systemName: section.kind.sfSymbol)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(isIncluded ? toneColor : palette.inkTertiary)

                    Text(section.kind.localizedTitle(localeCode: localeCode, template: template))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(isIncluded ? palette.inkPrimary : palette.inkTertiary)

                    Text("\(section.items.count)")
                        .plumeFont(PlumeTypography.badgeCount)
                        .foregroundStyle(isIncluded ? toneColor : palette.inkTertiary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1.5)
                        .background(Capsule().fill(isIncluded ? toneSoftColor : palette.surfaceSubtle))

                    Spacer(minLength: 8)

                    Button {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                            onToggleIncluded()
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: isIncluded ? "checkmark.square.fill" : "square")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(isIncluded ? palette.accentPrimary : palette.inkTertiary)
                            Text(l("status_report.card.include_section"))
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(isIncluded ? palette.inkSecondary : palette.inkTertiary)
                        }
                    }
                    .buttonStyle(PlumePressButtonStyle())
                    .focusEffectDisabled()
                }

                if section.items.isEmpty {
                    Text(l("status_report.card.empty_section"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkTertiary)
                } else {
                    VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                        ForEach(section.items) { item in
                            bulletRow(item)
                        }
                    }
                    .opacity(isIncluded ? 1.0 : 0.55)
                }
            }
        }
    }

    private func bulletRow(_ item: StatusReportBulletItem) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(item.statusLabel)
                    .plumeFont(PlumeTypography.keycap)
                    .fontWeight(.semibold)
                    .foregroundStyle(toneColor)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1.5)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(toneSoftColor))
                    .fixedSize()

                Text(item.headline)
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if outputMode == .bilingualParallel, !item.bilingualSubtitle.isEmpty {
                Text(item.bilingualSubtitle)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.leading, 4)
            }

            PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 4) {
                if !item.ownerOrSender.isEmpty {
                    HStack(spacing: 3) {
                        Image(systemName: "person.circle")
                            .font(.system(size: 10, weight: .medium))
                        Text(item.ownerOrSender)
                            .plumeFont(PlumeTypography.caption)
                    }
                    .foregroundStyle(palette.inkTertiary)
                    .padding(.trailing, 2)
                }

                ForEach(item.citationTags, id: \.self) { tag in
                    if let citation = citationsByTag[tag] {
                        CitationPillButton(
                            citation: citation,
                            localeCode: localeCode,
                            onTap: { onSelectCitation(citation) }
                        )
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, PlumeMetrics.space2 + 2)
        .padding(.vertical, PlumeMetrics.space2)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .fill(palette.surfaceSubtle.opacity(palette.isDark ? 0.65 : 0.85))
        )
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .strokeBorder(palette.borderSubtle, lineWidth: 1)
        )
    }
}

// MARK: - Provenance & Markdown Preview Cards

package struct StatusReportProvenanceCard: View {
    package let citations: [StatusReportCitation]
    package let localeCode: String
    package let onSelectCitation: (StatusReportCitation) -> Void

    @Environment(\.plumePalette) private var palette

    package init(
        citations: [StatusReportCitation],
        localeCode: String,
        onSelectCitation: @escaping (StatusReportCitation) -> Void
    ) {
        self.citations = citations
        self.localeCode = localeCode
        self.onSelectCitation = onSelectCitation
    }

    package var body: some View {
        let resolved = InboxStatusReportL10n.resolvedLocaleCode(from: localeCode)
        let locale = Locale(identifier: resolved == "zh-Hans" ? "zh_Hans" : "en")
        let title = String(
            format: InboxStatusReportL10n.string("status_report.card.provenance_title", localeCode: localeCode),
            locale: locale,
            Int64(citations.count)
        )

        PlumeGlassCard(cornerRadius: PlumeMetrics.radiusMd, elevation: .flat) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                Text(title)
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkTertiary)

                PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                    ForEach(citations) { citation in
                        Button {
                            onSelectCitation(citation)
                        } label: {
                            HStack(spacing: 5) {
                                Text("[\(citation.id)]")
                                    .plumeFont(PlumeTypography.keycap)
                                    .fontWeight(.bold)
                                    .foregroundStyle(palette.accentPrimary)
                                Text(citation.languageBadge)
                                    .plumeFont(PlumeTypography.keycap)
                                    .foregroundStyle(palette.accentAi)
                                Text("\(citation.senderName): \(citation.subject)")
                                    .plumeFont(PlumeTypography.caption)
                                    .foregroundStyle(palette.inkPrimary)
                                    .lineLimit(1)
                                    .truncationMode(.tail)
                                    .frame(maxWidth: 260, alignment: .leading)
                            }
                            .padding(.horizontal, 7)
                            .padding(.vertical, 4)
                            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.surfaceSubtle))
                            .overlay(
                                PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                                    .strokeBorder(palette.borderSubtle, lineWidth: 1)
                            )
                        }
                        .buttonStyle(PlumePressButtonStyle())
                        .focusEffectDisabled()
                        .help("[\(citation.id)] \(citation.senderName) — \(citation.subject)")
                    }
                }
            }
        }
    }
}

package struct StatusReportMarkdownPreviewCard: View {
    package let markdown: String
    package let localeCode: String
    @Binding package var isExpanded: Bool

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    package init(
        markdown: String,
        localeCode: String,
        isExpanded: Binding<Bool>
    ) {
        self.markdown = markdown
        self.localeCode = localeCode
        self._isExpanded = isExpanded
    }

    private func l(_ key: String) -> String {
        InboxStatusReportL10n.string(key, localeCode: localeCode)
    }

    package var body: some View {
        PlumeGlassCard(cornerRadius: PlumeMetrics.radiusMd, elevation: .flat) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                HStack {
                    Label(l("status_report.card.markdown_preview"), systemImage: "doc.plaintext")
                        .plumeFont(PlumeTypography.sectionHeader)
                        .foregroundStyle(palette.inkSecondary)
                    Spacer()
                    Button(l(isExpanded ? "status_report.card.hide_markdown" : "status_report.card.show_markdown")) {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                            isExpanded.toggle()
                        }
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                }

                if isExpanded {
                    Text(markdown)
                        .font(.system(size: 11.5, design: .monospaced))
                        .foregroundStyle(palette.inkPrimary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(PlumeMetrics.space2 + 2)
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

private struct CitationPillButton: View {
    let citation: StatusReportCitation
    let localeCode: String
    let onTap: () -> Void

    @Environment(\.plumePalette) private var palette
    @State private var isHovering: Bool = false

    var body: some View {
        let resolved = InboxStatusReportL10n.resolvedLocaleCode(from: localeCode)
        let locale = Locale(identifier: resolved == "zh-Hans" ? "zh_Hans" : "en")
        let helpString = String(
            format: InboxStatusReportL10n.string("status_report.card.citation_tooltip", localeCode: localeCode),
            locale: locale,
            citation.id,
            citation.senderName,
            citation.subject
        )

        Button(action: onTap) {
            HStack(spacing: 3) {
                Text("[\(citation.id)]")
                    .plumeFont(PlumeTypography.keycap)
                    .fontWeight(.bold)
                Image(systemName: "arrow.up.right")
                    .font(.system(size: 8.5, weight: .semibold))
            }
            .foregroundStyle(palette.accentPrimary)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(
                Capsule().fill(
                    isHovering
                        ? palette.accentPrimary.opacity(palette.isDark ? 0.28 : 0.18)
                        : palette.accentPrimarySoft
                )
            )
            .overlay(
                Capsule().strokeBorder(
                    palette.accentPrimary.opacity(palette.isDark ? 0.34 : 0.24),
                    lineWidth: 0.75
                )
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .onHover { isHovering = $0 }
        .help(helpString)
        .accessibilityLabel(helpString)
    }
}
