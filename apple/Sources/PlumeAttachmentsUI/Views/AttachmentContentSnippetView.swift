import PlumeModels
import PlumeAppCore
import PlumeAttachmentsKit
import SwiftUI

/// Compact Atelier snippet card displaying a highlighted full-text search match inside an attachment row or detail view.
package struct AttachmentContentSnippetView: View {
    package let match: AttachmentContentMatch
    package let localeCode: String
    package var showMatchBadge: Bool = true
    package var lineLimit: Int = 2

    @Environment(\.plumePalette) private var palette

    private var highlightedAttributedSnippet: AttributedString {
        var attributed = AttributedString(match.snippet)
        attributed.foregroundColor = palette.inkSecondary

        if let range = match.highlightRange(in: match.snippet),
           let lower = AttributedString.Index(range.lowerBound, within: attributed),
           let upper = AttributedString.Index(range.upperBound, within: attributed),
           lower < upper {
            attributed[lower..<upper].foregroundColor = palette.inkPrimary
            attributed[lower..<upper].backgroundColor = palette.accentPrimary.opacity(palette.isDark ? 0.36 : 0.20)
            attributed[lower..<upper].font = .system(size: 11.5, weight: .semibold, design: .default)
        }
        return attributed
    }


    package init(
        match: AttachmentContentMatch,
        localeCode: String,
        showMatchBadge: Bool = true,
        lineLimit: Int = 2
    ) {
        self.match = match
        self.localeCode = localeCode
        self.showMatchBadge = showMatchBadge
        self.lineLimit = lineLimit
    }
    package var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            if showMatchBadge {
                HStack(spacing: 4) {
                    Image(systemName: "text.magnifyingglass")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(palette.accentPrimary)
                    Text(AttachmentContentIndexL10n.string("attachment_index.badge.content_match", localeCode: localeCode))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.accentPrimary)
                    if match.matchCount > 1 {
                        Text("×\(match.matchCount)")
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkTertiary)
                            .monospacedDigit()
                    }
                    if match.extractionMethod == .visionOCR {
                        Spacer(minLength: 4)
                        HStack(spacing: 3) {
                            Image(systemName: "viewfinder")
                                .font(.system(size: 8.5, weight: .semibold))
                            Text(AttachmentContentIndexL10n.string("attachment_index.badge.ocr", localeCode: localeCode))
                                .plumeFont(PlumeTypography.timestamp)
                                .fontWeight(.semibold)
                        }
                        .foregroundStyle(palette.accentPrimary)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(palette.accentPrimarySoft))
                        .fixedSize(horizontal: true, vertical: false)
                    }
                }
            }

            Text(highlightedAttributedSnippet)
                .plumeFont(PlumeTypography.caption)
                .lineLimit(lineLimit)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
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

/// Detail card showing extraction status, page/character counts, highlighted excerpt preview, and index/copy actions.
package struct AttachmentExtractedContentCardView: View {
    package let item: IndexedAttachmentItem
    @Bindable package var store: AppStore

    @Environment(\.plumePalette) private var palette
    @State private var isIndexingSingle: Bool = false

    private var localeCode: String { store.effectiveLocaleCode }
    private var record: AttachmentContentRecord? { store.attachmentContentRecord(for: item.id) }
    private var safetyReport: AttachmentSafetyReport {
        AttachmentSafetyAnalyzer.assess(
            filename: item.filename,
            contentType: item.contentType,
            sizeBytes: item.sizeBytes
        )
    }

    private var isImage: Bool {
        AttachmentVisionOCR.isImageSupported(filename: item.filename, contentType: item.contentType)
    }

    private var isPDF: Bool {
        let ext = (item.filename as NSString).pathExtension.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let mime = item.contentType.split(separator: ";", maxSplits: 1).first.map(String.init)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased() ?? ""
        return ext == "pdf" || mime == "application/pdf" || mime == "application/x-pdf"
    }

    private var supportsOCR: Bool {
        isImage || isPDF
    }

    private var isSupported: Bool {
        AttachmentContentExtractor.isSupported(filename: item.filename, contentType: item.contentType)
    }

    private var canIndex: Bool {
        !safetyReport.isHighRisk
            && isSupported
            && !(isImage && !store.isVisionOCREnabled)
            && item.sizeBytes <= UInt64(AttachmentContentLimits.maxInputBytes)
    }

    private var statusBadge: (title: String, tint: Color, softBg: Color) {
        guard let record else {
            if safetyReport.isHighRisk {
                return (
                    AttachmentContentIndexL10n.string("attachment_index.badge.unsafe_skipped", localeCode: localeCode),
                    palette.accentDanger,
                    palette.accentDangerSoft
                )
            }
            if !isSupported {
                return (
                    AttachmentContentIndexL10n.string("attachment_index.badge.unsupported", localeCode: localeCode),
                    palette.inkSecondary,
                    palette.surfaceSubtle
                )
            }
            return (
                AttachmentContentIndexL10n.string("attachment_index.badge.not_indexed", localeCode: localeCode),
                palette.inkSecondary,
                palette.surfaceSubtle
            )
        }

        switch record.status {
        case .indexed:
            return (
                AttachmentContentIndexL10n.string("attachment_index.badge.indexed", localeCode: localeCode),
                palette.accentSuccess,
                palette.accentSuccessSoft
            )
        case .noText:
            return (
                AttachmentContentIndexL10n.string("attachment_index.badge.no_text", localeCode: localeCode),
                palette.accentWarning,
                palette.accentWarningSoft
            )
        case .skippedUnsafe:
            return (
                AttachmentContentIndexL10n.string("attachment_index.badge.unsafe_skipped", localeCode: localeCode),
                palette.accentDanger,
                palette.accentDangerSoft
            )
        case .skippedTooLarge:
            return (
                AttachmentContentIndexL10n.string("attachment_index.badge.too_large", localeCode: localeCode),
                palette.accentWarning,
                palette.accentWarningSoft
            )
        case .skippedUnsupported:
            return (
                AttachmentContentIndexL10n.string("attachment_index.badge.unsupported", localeCode: localeCode),
                palette.inkSecondary,
                palette.surfaceSubtle
            )
        case .failed:
            return (
                AttachmentContentIndexL10n.string("attachment_index.badge.failed", localeCode: localeCode),
                palette.accentDanger,
                palette.accentDangerSoft
            )
        }
    }

    private var hintMessage: String {
        guard let record else {
            if safetyReport.isHighRisk {
                return AttachmentContentIndexL10n.string("attachment_index.detail.unsafe_hint", localeCode: localeCode)
            }
            if isImage && !store.isVisionOCREnabled {
                return AttachmentContentIndexL10n.string("attachment_index.detail.ocr_disabled_hint", localeCode: localeCode)
            }
            if !isSupported {
                return AttachmentContentIndexL10n.string("attachment_index.detail.unsupported_hint", localeCode: localeCode)
            }
            return AttachmentContentIndexL10n.string("attachment_index.detail.empty_prompt", localeCode: localeCode)
        }
        switch record.status {
        case .indexed: return ""
        case .noText:
            if isPDF && !store.isVisionOCREnabled {
                return AttachmentContentIndexL10n.string("attachment_index.detail.ocr_disabled_hint", localeCode: localeCode)
            }
            return AttachmentContentIndexL10n.string("attachment_index.detail.no_text_hint", localeCode: localeCode)
        case .skippedUnsafe: return AttachmentContentIndexL10n.string("attachment_index.detail.unsafe_hint", localeCode: localeCode)
        case .skippedUnsupported:
            if isImage && !store.isVisionOCREnabled {
                return AttachmentContentIndexL10n.string("attachment_index.detail.ocr_disabled_hint", localeCode: localeCode)
            }
            return AttachmentContentIndexL10n.string("attachment_index.detail.unsupported_hint", localeCode: localeCode)
        case .skippedTooLarge: return AttachmentContentIndexL10n.string("attachment_index.detail.too_large_hint", localeCode: localeCode)
        case .failed: return AttachmentContentIndexL10n.string("attachment_index.detail.failed_hint", localeCode: localeCode)
        }
    }

    private var previewAttributedText: AttributedString {
        guard let text = record?.extractedText, !text.isEmpty else { return AttributedString("") }
        let limit = AttachmentContentLimits.maxDetailPreviewChars
        let preview = text.count > limit ? String(text.prefix(limit)) : text
        var attributed = AttributedString(preview)
        attributed.foregroundColor = palette.inkPrimary

        let query = store.attachmentSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        if store.includeAttachmentContentSearch, !query.isEmpty {
            let tokens = query.split(whereSeparator: { $0.isWhitespace }).map(String.init)
            let terms = ([query] + tokens).filter { !$0.isEmpty }
            for term in terms {
                var searchStart = preview.startIndex
                while searchStart < preview.endIndex,
                      let found = preview.range(
                        of: term,
                        options: [.caseInsensitive, .diacriticInsensitive],
                        range: searchStart..<preview.endIndex
                      ) {
                    if let lower = AttributedString.Index(found.lowerBound, within: attributed),
                       let upper = AttributedString.Index(found.upperBound, within: attributed),
                       lower < upper {
                        attributed[lower..<upper].backgroundColor = palette.accentPrimary.opacity(palette.isDark ? 0.36 : 0.22)
                        attributed[lower..<upper].font = .system(size: 12.5, weight: .semibold, design: .default)
                    }
                    if found.upperBound >= preview.endIndex { break }
                    searchStart = found.upperBound
                }
            }
        }
        return attributed
    }


    package init(
        item: IndexedAttachmentItem,
        store: AppStore
    ) {
        self.item = item
        self.store = store
    }
    package var body: some View {
        let badge = statusBadge
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(
                top: PlumeMetrics.space4,
                leading: PlumeMetrics.space4,
                bottom: PlumeMetrics.space4,
                trailing: PlumeMetrics.space4
            ),
            elevation: .card
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                HStack(spacing: PlumeMetrics.space2) {
                    Text(AttachmentContentIndexL10n.string("attachment_index.detail.section", localeCode: localeCode))
                        .plumeFont(PlumeTypography.sectionHeader)
                        .foregroundStyle(palette.inkTertiary)

                    Text(badge.title)
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(badge.tint)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(badge.softBg))
                        .fixedSize(horizontal: true, vertical: false)

                    if record?.extractionMethod == .visionOCR {
                        let ocrText: String = {
                            if let ocrPages = record?.ocrPageCount, ocrPages > 0 {
                                return ocrPages == 1
                                    ? AttachmentContentIndexL10n.string("attachment_index.badge.ocr_page_single", localeCode: localeCode)
                                    : AttachmentContentIndexL10n.format("attachment_index.badge.ocr_pages", localeCode: localeCode, Int64(ocrPages))
                            }
                            return AttachmentContentIndexL10n.string("attachment_index.badge.ocr", localeCode: localeCode)
                        }()
                        HStack(spacing: 3.5) {
                            Image(systemName: "viewfinder")
                                .font(.system(size: 9.5, weight: .semibold))
                            Text(ocrText)
                                .plumeFont(PlumeTypography.timestamp)
                                .fontWeight(.semibold)
                                .monospacedDigit()
                        }
                        .foregroundStyle(palette.accentPrimary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(palette.accentPrimarySoft))
                        .fixedSize(horizontal: true, vertical: false)
                    } else if let pages = record?.pageCount, pages > 0 {
                        Text(
                            pages == 1
                                ? AttachmentContentIndexL10n.string("attachment_index.detail.page_single", localeCode: localeCode)
                                : AttachmentContentIndexL10n.format("attachment_index.detail.pages_count", localeCode: localeCode, Int64(pages))
                        )
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                        .monospacedDigit()
                    }

                    if let record, record.characterCount > 0 {
                        Text(
                            AttachmentContentIndexL10n.format(
                                "attachment_index.detail.chars_count",
                                localeCode: localeCode,
                                Int64(record.characterCount)
                            )
                        )
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                        .monospacedDigit()
                    }

                    Spacer(minLength: PlumeMetrics.space2)

                    if let record, !record.extractedText.isEmpty {
                        Button {
                            store.copyExtractedAttachmentText(for: item)
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "doc.on.doc")
                                    .font(.system(size: 10.5, weight: .medium))
                                Text(AttachmentContentIndexL10n.string("attachment_index.action.copy_text", localeCode: localeCode))
                            }
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.medium)
                            .foregroundStyle(palette.inkPrimary)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                        }
                        .buttonStyle(PlumePressButtonStyle())
                        .focusEffectDisabled()
                        .fixedSize(horizontal: true, vertical: false)
                    }

                    if canIndex {
                        Button {
                            Task {
                                isIndexingSingle = true
                                defer { isIndexingSingle = false }
                                await store.indexAttachmentContent(for: item, force: true)
                            }
                        } label: {
                            HStack(spacing: 5) {
                                if isIndexingSingle {
                                    ProgressView()
                                        .controlSize(.small)
                                        .scaleEffect(0.7)
                                        .frame(width: 11, height: 11)
                                } else {
                                    Image(systemName: record == nil ? "text.viewfinder" : "arrow.clockwise")
                                        .font(.system(size: 10.5, weight: .semibold))
                                }
                                Text(
                                    AttachmentContentIndexL10n.string(
                                        record == nil ? "attachment_index.action.index_now" : "attachment_index.action.reindex",
                                        localeCode: localeCode
                                    )
                                )
                            }
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.accentPrimary)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentPrimarySoft))
                        }
                        .buttonStyle(PlumePressButtonStyle())
                        .focusEffectDisabled()
                        .fixedSize(horizontal: true, vertical: false)
                        .disabled(isIndexingSingle)
                    }
                }

                if let record, !record.extractedText.isEmpty {
                    ScrollView {
                        Text(previewAttributedText)
                            .plumeFont(PlumeTypography.callout)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxHeight: 180)
                    .padding(PlumeMetrics.space3)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                            .fill(palette.surfaceSubtle)
                    )
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                            .strokeBorder(palette.borderSubtle, lineWidth: 1)
                    )

                    if record.extractedText.count > AttachmentContentLimits.maxDetailPreviewChars {
                        Text(
                            AttachmentContentIndexL10n.format(
                                "attachment_index.detail.truncated_notice",
                                localeCode: localeCode,
                                Int64(AttachmentContentLimits.maxDetailPreviewChars)
                            )
                        )
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                    }
                } else {
                    Text(hintMessage)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                if supportsOCR {
                    HStack(spacing: PlumeMetrics.space2) {
                        Button {
                            store.isVisionOCREnabled.toggle()
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: store.isVisionOCREnabled ? "viewfinder.circle.fill" : "viewfinder")
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundStyle(store.isVisionOCREnabled ? palette.accentPrimary : palette.inkTertiary)
                                Text(AttachmentContentIndexL10n.string("attachment_index.toggle.ocr", localeCode: localeCode))
                                    .plumeFont(PlumeTypography.timestamp)
                                    .fontWeight(store.isVisionOCREnabled ? .semibold : .medium)
                                    .foregroundStyle(store.isVisionOCREnabled ? palette.inkPrimary : palette.inkSecondary)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3.5)
                            .background(
                                Capsule().fill(store.isVisionOCREnabled ? palette.surfaceSelection : palette.surfaceSubtle)
                            )
                            .overlay(
                                Capsule().strokeBorder(
                                    store.isVisionOCREnabled ? palette.surfaceSelectionBorder : palette.borderSubtle,
                                    lineWidth: 1
                                )
                            )
                        }
                        .buttonStyle(PlumePressButtonStyle())
                        .focusEffectDisabled()
                        .fixedSize(horizontal: true, vertical: false)
                        .help(AttachmentContentIndexL10n.string("attachment_index.toggle.ocr_help", localeCode: localeCode))

                        if !store.isVisionOCREnabled {
                            Text(AttachmentContentIndexL10n.string("attachment_index.detail.ocr_disabled_hint", localeCode: localeCode))
                                .plumeFont(PlumeTypography.timestamp)
                                .foregroundStyle(palette.inkTertiary)
                                .lineLimit(1)
                                .truncationMode(.tail)
                        }
                    }
                }
            }
        }
    }
}

/// Compact toggle chip next to the search capsule in AttachmentsHubView to include extracted attachment text.
package struct AttachmentContentSearchToggleChip: View {
    @Bindable package var store: AppStore

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion


    package init(
        store: AppStore
    ) {
        self.store = store
    }
    package var body: some View {
        let isActive = store.includeAttachmentContentSearch
        Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                store.includeAttachmentContentSearch.toggle()
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "text.magnifyingglass")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(isActive ? palette.accentPrimary : palette.inkTertiary)
                Text(AttachmentContentIndexL10n.string("attachment_index.toggle.content", localeCode: store.effectiveLocaleCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(isActive ? .semibold : .medium)
                    .foregroundStyle(isActive ? palette.inkPrimary : palette.inkSecondary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(Capsule().fill(isActive ? palette.surfaceSelection : palette.surfaceSubtle))
            .overlay(
                Capsule().strokeBorder(
                    isActive ? palette.surfaceSelectionBorder : palette.borderSubtle,
                    lineWidth: 1
                )
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
        .help(AttachmentContentIndexL10n.string("attachment_index.toggle.content_help", localeCode: store.effectiveLocaleCode))
    }
}

/// One-click batch indexing button with live `N / M` progress and cancel support.
package struct AttachmentIndexContentsButton: View {
    @Bindable package var store: AppStore

    @Environment(\.plumePalette) private var palette


    package init(
        store: AppStore
    ) {
        self.store = store
    }
    package var body: some View {
        let isIndexing = store.isIndexingAttachmentContents
        let progress = store.attachmentIndexingProgress
        Button {
            store.startOrToggleBatchAttachmentContentIndexing()
        } label: {
            HStack(spacing: 4.5) {
                if isIndexing {
                    ProgressView()
                        .controlSize(.small)
                        .scaleEffect(0.65)
                        .frame(width: 11, height: 11)
                    Text(
                        AttachmentContentIndexL10n.format(
                            "attachment_index.progress.running",
                            localeCode: store.effectiveLocaleCode,
                            Int64(progress.done),
                            Int64(progress.total)
                        )
                    )
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.accentPrimary)
                    .monospacedDigit()
                    .lineLimit(1)
                } else {
                    Image(systemName: "text.viewfinder")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(palette.inkSecondary)
                    Text(AttachmentContentIndexL10n.string("attachment_index.action.index_contents", localeCode: store.effectiveLocaleCode))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4.5)
            .background(Capsule().fill(isIndexing ? palette.accentPrimarySoft : palette.surfaceSubtle))
            .overlay(
                Capsule().strokeBorder(
                    isIndexing ? palette.accentPrimary.opacity(palette.isDark ? 0.34 : 0.22) : palette.borderSubtle,
                    lineWidth: 1
                )
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
        .help(
            AttachmentContentIndexL10n.string(
                isIndexing ? "attachment_index.action.cancel" : "attachment_index.action.index_contents_help",
                localeCode: store.effectiveLocaleCode
            )
        )
    }
}
