import PlumeAppCore
import PlumeAttachmentsKit
import SwiftUI

package struct AttachmentExtractionHeader: View {
    private let localeCode: String
    private let badge: (title: String, tint: Color, softBg: Color)
    private let record: AttachmentContentRecord?
    private let canIndex: Bool
    private let isIndexing: Bool
    private let onCopy: () -> Void
    private let onIndex: () -> Void

    @Environment(\.plumePalette) private var palette

    package init(
        localeCode: String,
        badge: (title: String, tint: Color, softBg: Color),
        record: AttachmentContentRecord?,
        canIndex: Bool,
        isIndexing: Bool,
        onCopy: @escaping () -> Void,
        onIndex: @escaping () -> Void
    ) {
        self.localeCode = localeCode
        self.badge = badge
        self.record = record
        self.canIndex = canIndex
        self.isIndexing = isIndexing
        self.onCopy = onCopy
        self.onIndex = onIndex
    }

    package var body: some View {
        // 按本地化标签的实际宽度选择布局，避免为不同语言写死断点。
        ViewThatFits(in: .horizontal) {
            HStack(spacing: PlumeMetrics.space2) {
                title
                metadata
                if showsCopy || canIndex {
                    Spacer(minLength: 0)
                    actions
                }
            }

            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                AttachmentFlowLayout(horizontalSpacing: PlumeMetrics.space2) {
                    title
                    metadata
                }
                if showsCopy || canIndex {
                    AttachmentFlowLayout(horizontalSpacing: PlumeMetrics.space2) {
                        actions
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var showsCopy: Bool {
        record?.extractedText.isEmpty == false
    }

    private var title: some View {
        Text(AttachmentContentIndexL10n.string("attachment_index.detail.section", localeCode: localeCode))
            .plumeFont(PlumeTypography.sectionHeader)
            .foregroundStyle(palette.inkTertiary)
            .accessibilityAddTraits(.isHeader)
            .fixedSize(horizontal: true, vertical: false)
    }

    @ViewBuilder
    private var metadata: some View {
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
            .fixedSize(horizontal: true, vertical: false)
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
            .fixedSize(horizontal: true, vertical: false)
        }
    }

    @ViewBuilder
    private var actions: some View {
        if showsCopy {
            Button(action: onCopy) {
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
            Button(action: onIndex) {
                HStack(spacing: 5) {
                    if isIndexing {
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
            .disabled(isIndexing)
        }
    }
}
