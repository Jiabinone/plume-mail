import PlumeAppCore
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// Live parallel bilingual preview canvas supporting all 3 print layouts, Fact-Guard audit chips,
/// inline paragraph translation editing, and terminology footnote tables.
package struct BilingualExportAiPreviewView: View {
    package let document: BilingualExportDocument
    package let detail: MessageDetail
    package let options: BilingualExportOptions
    package let localeCode: String
    package let onUpdateParagraph: (Int, String?) -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var editingParagraphIndex: Int? = nil
    @State private var draftTranslation: String = ""

    package init(
        document: BilingualExportDocument,
        detail: MessageDetail,
        options: BilingualExportOptions,
        localeCode: String,
        onUpdateParagraph: @escaping (Int, String?) -> Void
    ) {
        self.document = document
        self.detail = detail
        self.options = options
        self.localeCode = localeCode
        self.onUpdateParagraph = onUpdateParagraph
    }

    private func l(_ key: String) -> String {
        BilingualExportAiL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        let template = BilingualExportAiL10n.string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }

    package var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    factGuardBanner(scrollProxy: proxy)

                    if options.includeMetadataHeader {
                        metadataHeaderCard
                    }

                    if options.includeExecutiveAbstract,
                       (!document.originalAbstract.isEmpty || !document.translatedAbstract.isEmpty) {
                        abstractCard
                    }

                    if document.paragraphs.isEmpty {
                        emptyParagraphsCard
                    } else {
                        bodyLayoutSection
                    }

                    if options.includeGlossaryFootnotes,
                       (!document.glossaryTerms.isEmpty || !document.translatorNote.isEmpty) {
                        glossarySectionCard
                    }
                }
                .padding(PlumeMetrics.space4)
            }
            .background(palette.canvasDetail)
        }
    }

    // MARK: - Fact-Guard Banner

    private func factGuardBanner(scrollProxy: ScrollViewProxy) -> some View {
        let issues = document.factIssues
        let isClean = issues.isEmpty
        let tint = isClean ? palette.accentSuccess : palette.accentWarning
        let soft = isClean ? palette.accentSuccessSoft : palette.accentWarningSoft

        return PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 10, leading: 14, bottom: 10, trailing: 14),
            elevation: .flat,
            accentBarColor: tint,
            tint: tint
        ) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: isClean ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(tint)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(
                            isClean
                                ? l("bilingual_export.fact.verified_title")
                                : lf("bilingual_export.fact.warning_title", Int64(issues.count))
                        )
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)

                        Text(
                            isClean
                                ? lf("bilingual_export.fact.verified_subtitle", Int64(document.paragraphs.count))
                                : l("bilingual_export.fact.warning_subtitle")
                        )
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                    }
                    Spacer(minLength: 0)
                }

                if !isClean {
                    PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                        ForEach(issues) { issue in
                            Button {
                                beginEditing(paragraphIndex: issue.paragraphIndex)
                                withAnimation(PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion)) {
                                    scrollProxy.scrollTo("para-\(issue.paragraphIndex)", anchor: .center)
                                }
                            } label: {
                                HStack(spacing: 5) {
                                    Text(lf("bilingual_export.fact.paragraph_badge", Int64(issue.paragraphIndex + 1)))
                                        .fontWeight(.semibold)
                                    Text(issue.localizedKindTitle(localeCode: localeCode))
                                        .foregroundStyle(palette.inkSecondary)
                                    Text(issue.token)
                                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                }
                                .plumeFont(PlumeTypography.timestamp)
                                .foregroundStyle(tint)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3.5)
                                .background(Capsule().fill(soft))
                                .overlay(Capsule().strokeBorder(tint.opacity(0.35), lineWidth: 1))
                            }
                            .buttonStyle(PlumePressButtonStyle())
                        }
                    }
                }
            }
        }
    }

    // MARK: - Metadata & Abstract Cards

    private var metadataHeaderCard: some View {
        let summary = detail.summary
        let senderText = options.stripPrivateRoutingHeaders
            ? (summary.from.name?.trimmingCharacters(in: .whitespacesAndNewlines).nonEmptyOrFallback(summary.from.address) ?? summary.from.address)
            : formattedEmail(summary.from)
        let recipientText = summary.to.map { addr in
            options.stripPrivateRoutingHeaders
                ? (addr.name?.trimmingCharacters(in: .whitespacesAndNewlines).nonEmptyOrFallback(addr.address) ?? addr.address)
                : formattedEmail(addr)
        }.joined(separator: ", ")

        return PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 14),
            elevation: .card
        ) {
            VStack(alignment: .leading, spacing: 6) {
                Text(l("bilingual_export.doc.subject_pair").uppercased())
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkTertiary)

                Text(document.originalSubject.isEmpty ? "(No Subject)" : document.originalSubject)
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                    .textSelection(.enabled)

                if !document.translatedSubject.isEmpty {
                    Text(document.translatedSubject)
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.accentPrimary)
                        .padding(.leading, 9)
                        .overlay(alignment: .leading) {
                            RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                                .fill(palette.accentPrimary)
                                .frame(width: 2.5)
                        }
                        .textSelection(.enabled)
                }

                Divider().overlay(palette.borderSubtle).padding(.vertical, 2)

                HStack(spacing: 14) {
                    metaChip(label: l("bilingual_export.doc.from"), value: senderText)
                    if !recipientText.isEmpty {
                        metaChip(label: l("bilingual_export.doc.to"), value: recipientText)
                    }
                    metaChip(
                        label: l("bilingual_export.doc.date"),
                        value: MessageExportHelper.formatRFC2822Date(timestamp: summary.dateTs)
                    )
                }
            }
        }
    }

    private func metaChip(label: String, value: String) -> some View {
        HStack(spacing: 4) {
            Text("\(label):")
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)
            Text(value)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(1)
                .truncationMode(.middle)
        }
    }

    private var abstractCard: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 14),
            elevation: .flat,
            accentBarColor: palette.accentAi,
            tint: palette.accentAi
        ) {
            VStack(alignment: .leading, spacing: 6) {
                Text(l("bilingual_export.preview.abstract_title").uppercased())
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.accentAi)
                if !document.translatedAbstract.isEmpty {
                    Text(document.translatedAbstract)
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.inkPrimary)
                        .textSelection(.enabled)
                }
                if !document.originalAbstract.isEmpty {
                    Text(document.originalAbstract)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .textSelection(.enabled)
                }
            }
        }
    }

    private var emptyParagraphsCard: some View {
        PlumeGlassCard(cornerRadius: PlumeMetrics.radiusMd, elevation: .flat) {
            Text(l("bilingual_export.preview.empty_body"))
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: - 3 Layout Renderers

    @ViewBuilder
    private var bodyLayoutSection: some View {
        switch options.layout {
        case .sideBySide:
            sideBySideLayout
        case .interleaved:
            interleavedLayout
        case .translationFirstWithAppendix:
            translationFirstLayout
        }
    }

    private var sideBySideLayout: some View {
        VStack(spacing: 0) {
            HStack(spacing: PlumeMetrics.space3) {
                Text(l("bilingual_export.preview.original_col").uppercased())
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkTertiary)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Text("\(l("bilingual_export.preview.translated_col").uppercased()) · \(document.targetLanguage.nativeName)")
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.accentPrimary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(palette.surfaceSubtle)
            .clipShape(
                UnevenRoundedRectangle(
                    topLeadingRadius: PlumeMetrics.radiusMd,
                    bottomLeadingRadius: 0,
                    bottomTrailingRadius: 0,
                    topTrailingRadius: PlumeMetrics.radiusMd,
                    style: .continuous
                )
            )
            .overlay(
                UnevenRoundedRectangle(
                    topLeadingRadius: PlumeMetrics.radiusMd,
                    bottomLeadingRadius: 0,
                    bottomTrailingRadius: 0,
                    topTrailingRadius: PlumeMetrics.radiusMd,
                    style: .continuous
                )
                .strokeBorder(palette.borderSubtle, lineWidth: 1)
            )

            ForEach(document.paragraphs) { paragraph in
                VStack(spacing: 0) {
                    HStack(alignment: .top, spacing: PlumeMetrics.space3) {
                        Text(paragraph.originalText)
                            .plumeFont(paragraph.isHeading ? PlumeTypography.cardTitle : PlumeTypography.body)
                            .foregroundStyle(palette.inkSecondary)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)

                        Rectangle()
                            .fill(palette.borderSubtle)
                            .frame(width: 1)

                        translatedParagraphColumn(paragraph)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 11)
                    .background(
                        hasIssue(paragraph.index)
                            ? palette.accentWarningSoft.opacity(0.32)
                            : palette.surfaceCard
                    )

                    if paragraph.index != document.paragraphs.last?.index {
                        Divider().overlay(palette.borderSubtle)
                    }
                }
                .id("para-\(paragraph.index)")
            }
        }
        .clipShape(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd))
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                .strokeBorder(palette.borderSubtle, lineWidth: 1)
        )
    }

    private var interleavedLayout: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
            ForEach(document.paragraphs) { paragraph in
                PlumeGlassCard(
                    cornerRadius: PlumeMetrics.radiusMd,
                    padding: EdgeInsets(top: 11, leading: 14, bottom: 11, trailing: 14),
                    elevation: .card,
                    accentBarColor: hasIssue(paragraph.index) ? palette.accentWarning : nil
                ) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(paragraph.originalText)
                            .plumeFont(paragraph.isHeading ? PlumeTypography.cardTitle : PlumeTypography.callout)
                            .foregroundStyle(palette.inkSecondary)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)

                        translatedParagraphColumn(paragraph)
                            .padding(.leading, 10)
                            .padding(.vertical, 4)
                            .overlay(alignment: .leading) {
                                RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                                    .fill(palette.accentPrimary.opacity(0.8))
                                    .frame(width: 2.5)
                            }
                    }
                }
                .id("para-\(paragraph.index)")
            }
        }
    }

    private var translationFirstLayout: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            PlumeGlassCard(
                cornerRadius: PlumeMetrics.radiusMd,
                padding: EdgeInsets(top: 14, leading: 16, bottom: 14, trailing: 16),
                elevation: .card
            ) {
                VStack(alignment: .leading, spacing: 12) {
                    Text("\(l("bilingual_export.preview.translated_col").uppercased()) · \(document.targetLanguage.nativeName)")
                        .plumeFont(PlumeTypography.sectionHeader)
                        .foregroundStyle(palette.accentPrimary)

                    ForEach(document.paragraphs) { paragraph in
                        translatedParagraphColumn(paragraph)
                            .id("para-\(paragraph.index)")
                    }
                }
            }

            PlumeGlassCard(
                cornerRadius: PlumeMetrics.radiusMd,
                padding: EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 14),
                elevation: .flat
            ) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(l("bilingual_export.preview.appendix_title").uppercased())
                        .plumeFont(PlumeTypography.sectionHeader)
                        .foregroundStyle(palette.inkTertiary)

                    ForEach(document.paragraphs) { paragraph in
                        Text(paragraph.originalText)
                            .plumeFont(paragraph.isHeading ? PlumeTypography.callout : PlumeTypography.caption)
                            .fontWeight(paragraph.isHeading ? .semibold : .regular)
                            .foregroundStyle(palette.inkSecondary)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
        }
    }

    // MARK: - Inline Editable Paragraph Slot

    @ViewBuilder
    private func translatedParagraphColumn(_ paragraph: BilingualExportParagraph) -> some View {
        let isEditing = editingParagraphIndex == paragraph.index
        let issueCount = document.factIssues.filter { $0.paragraphIndex == paragraph.index }.count

        VStack(alignment: .leading, spacing: 6) {
            if isEditing {
                TextEditor(text: $draftTranslation)
                    .font(.system(size: 12.5))
                    .foregroundStyle(palette.inkPrimary)
                    .scrollContentBackground(.hidden)
                    .padding(6)
                    .frame(minHeight: 70, maxHeight: 150)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(palette.surfaceSubtle)
                    )
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .strokeBorder(palette.accentPrimary.opacity(0.55), lineWidth: 1)
                    )

                HStack(spacing: 8) {
                    PlumeSubtlePillButton(
                        title: l("bilingual_export.preview.edit_done"),
                        systemImage: "checkmark",
                        prominentTint: palette.accentPrimary,
                        horizontalPadding: 9
                    ) {
                        onUpdateParagraph(paragraph.index, draftTranslation)
                        editingParagraphIndex = nil
                    }

                    if paragraph.isEdited {
                        PlumeSubtlePillButton(
                            title: l("bilingual_export.preview.edit_reset"),
                            systemImage: "arrow.uturn.backward",
                            horizontalPadding: 8
                        ) {
                            onUpdateParagraph(paragraph.index, nil)
                            editingParagraphIndex = nil
                        }
                    }
                }
            } else {
                Text(paragraph.effectiveTranslatedText)
                    .plumeFont(paragraph.isHeading ? PlumeTypography.cardTitle : PlumeTypography.body)
                    .foregroundStyle(palette.inkPrimary)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)

                HStack(spacing: 6) {
                    if paragraph.isEdited {
                        Text(l("bilingual_export.preview.edited_badge"))
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.accentPrimary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1.5)
                            .background(Capsule().fill(palette.accentPrimarySoft))
                    }
                    if issueCount > 0 {
                        Text(lf("bilingual_export.fact.paragraph_badge", Int64(paragraph.index + 1)))
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.accentWarning)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1.5)
                            .background(Capsule().fill(palette.accentWarningSoft))
                    }
                    Spacer()
                    Button {
                        beginEditing(paragraphIndex: paragraph.index)
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "pencil")
                                .font(.system(size: 9.5, weight: .semibold))
                            Text(l("bilingual_export.preview.edit_btn"))
                                .plumeFont(PlumeTypography.timestamp)
                        }
                        .foregroundStyle(palette.inkTertiary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                                .fill(palette.surfaceSubtle)
                        )
                    }
                    .buttonStyle(PlumePressButtonStyle())
                }
            }
        }
    }

    // MARK: - Glossary & Nuance Card

    private var glossarySectionCard: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 14),
            elevation: .flat
        ) {
            VStack(alignment: .leading, spacing: 10) {
                Text(l("bilingual_export.preview.glossary_title").uppercased())
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkTertiary)

                if !document.glossaryTerms.isEmpty {
                    VStack(spacing: 0) {
                        HStack(spacing: PlumeMetrics.space2) {
                            Text(l("bilingual_export.preview.glossary_col_source"))
                                .frame(width: 160, alignment: .leading)
                            Text(l("bilingual_export.preview.glossary_col_target"))
                                .frame(width: 190, alignment: .leading)
                            Text(l("bilingual_export.preview.glossary_col_note"))
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkSecondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .background(palette.surfaceSubtle)

                        ForEach(document.glossaryTerms) { term in
                            HStack(alignment: .top, spacing: PlumeMetrics.space2) {
                                Text(term.sourceTerm)
                                    .plumeFont(PlumeTypography.caption)
                                    .fontWeight(.semibold)
                                    .foregroundStyle(palette.inkPrimary)
                                    .frame(width: 160, alignment: .leading)
                                Text(term.translatedTerm)
                                    .plumeFont(PlumeTypography.caption)
                                    .foregroundStyle(palette.accentPrimary)
                                    .frame(width: 190, alignment: .leading)
                                Text(term.note)
                                    .plumeFont(PlumeTypography.caption)
                                    .foregroundStyle(palette.inkSecondary)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 6)
                            Divider().overlay(palette.borderSubtle)
                        }
                    }
                    .clipShape(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm))
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .strokeBorder(palette.borderSubtle, lineWidth: 1)
                    )
                }

                if !document.translatorNote.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(l("bilingual_export.preview.nuance_title"))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.accentAi)
                        Text(document.translatorNote)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                            .textSelection(.enabled)
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(palette.accentAiSoft.opacity(0.45))
                    )
                }
            }
        }
    }

    // MARK: - Helpers

    private func beginEditing(paragraphIndex: Int) {
        guard let para = document.paragraphs.first(where: { $0.index == paragraphIndex }) else { return }
        draftTranslation = para.effectiveTranslatedText
        editingParagraphIndex = paragraphIndex
    }

    private func hasIssue(_ index: Int) -> Bool {
        document.factIssues.contains { $0.paragraphIndex == index }
    }

    private func formattedEmail(_ addr: EmailAddress) -> String {
        let name = addr.name?.trimmingCharacters(in: .whitespacesAndNewlines)
        if let name, !name.isEmpty, name.caseInsensitiveCompare(addr.address) != .orderedSame {
            return "\(name) <\(addr.address)>"
        }
        return addr.address
    }
}

private extension String {
    func nonEmptyOrFallback(_ fallback: String) -> String {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? fallback : trimmed
    }
}
