import PlumeModels
import PlumeAppCore
import PlumeComposeKit
import SwiftUI

private let skippedRowsDisplayCap = 100

/// Clickable Atelier warning pill that reveals exact duplicate CSV/TSV rows in a scrollable popover.
struct ComposeMailMergeDuplicatesBadgeButton: View {
    let duplicateRows: [MailMergeDuplicateRow]
    let duplicateCount: Int
    let localeCode: String

    @Environment(\.plumePalette) private var palette
    @State private var showPopover: Bool = false

    private var visibleRows: ArraySlice<MailMergeDuplicateRow> {
        duplicateRows.prefix(skippedRowsDisplayCap)
    }

    var body: some View {
        Button { showPopover.toggle() } label: {
            MailMergeDiagnosticsBadgePill(
                text: MailMergeL10n.format("merge.summary.duplicates_fmt", localeCode: localeCode, Int64(duplicateCount)),
                foreground: palette.accentWarning,
                background: palette.accentWarningSoft,
                borderColor: palette.accentWarning.opacity(palette.isDark ? 0.36 : 0.24),
                isOpen: showPopover
            )
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
        .fixedSize()
        .help(MailMergeL10n.string("merge.skipped.click_hint", localeCode: localeCode))
        .popover(isPresented: $showPopover, arrowEdge: .bottom) {
            MailMergeDiagnosticsPopoverShell(
                title: MailMergeL10n.format(
                    "merge.skipped.duplicates_title_fmt",
                    localeCode: localeCode,
                    Int64(duplicateCount)
                ),
                systemImage: "doc.on.doc",
                accentColor: palette.accentWarning,
                totalCount: duplicateRows.count,
                localeCode: localeCode
            ) {
                ForEach(visibleRows) { row in
                    HStack(spacing: PlumeMetrics.space2) {
                        rowNumberPill(row.rowNumber)
                        Text(row.email)
                            .font(.system(size: 11.5, design: .monospaced))
                            .foregroundStyle(palette.inkPrimary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Spacer(minLength: 4)
                        Text(
                            MailMergeL10n.format(
                                "merge.skipped.first_seen_fmt",
                                localeCode: localeCode,
                                Int64(row.firstSeenRowNumber)
                            )
                        )
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.accentWarning)
                        .fixedSize()
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.surfaceSubtle.opacity(0.65)))
                }
            }
        }
    }

    private func rowNumberPill(_ rowNumber: Int) -> some View {
        Text(MailMergeL10n.format("merge.skipped.row_fmt", localeCode: localeCode, Int64(rowNumber)))
            .plumeFont(PlumeTypography.timestamp)
            .foregroundStyle(palette.inkSecondary)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule().fill(palette.surfaceCard))
            .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1))
            .fixedSize()
    }
}

/// Clickable Atelier danger pill that reveals exact invalid/empty CSV/TSV rows in a scrollable popover.
struct ComposeMailMergeInvalidBadgeButton: View {
    let invalidRows: [MailMergeInvalidRow]
    let localeCode: String

    @Environment(\.plumePalette) private var palette
    @State private var showPopover: Bool = false

    private var visibleRows: ArraySlice<MailMergeInvalidRow> {
        invalidRows.prefix(skippedRowsDisplayCap)
    }

    var body: some View {
        Button { showPopover.toggle() } label: {
            MailMergeDiagnosticsBadgePill(
                text: MailMergeL10n.format("merge.summary.invalid_fmt", localeCode: localeCode, Int64(invalidRows.count)),
                foreground: palette.accentDanger,
                background: palette.accentDangerSoft,
                borderColor: palette.accentDanger.opacity(palette.isDark ? 0.36 : 0.24),
                isOpen: showPopover
            )
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
        .fixedSize()
        .help(MailMergeL10n.string("merge.skipped.click_hint", localeCode: localeCode))
        .popover(isPresented: $showPopover, arrowEdge: .bottom) {
            MailMergeDiagnosticsPopoverShell(
                title: MailMergeL10n.format(
                    "merge.skipped.invalid_title_fmt",
                    localeCode: localeCode,
                    Int64(invalidRows.count)
                ),
                systemImage: "exclamationmark.triangle.fill",
                accentColor: palette.accentDanger,
                totalCount: invalidRows.count,
                localeCode: localeCode
            ) {
                ForEach(visibleRows) { row in
                    let trimmedRaw = row.rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
                    let isEmptyValue = trimmedRaw.isEmpty
                    let reasonKey = row.reason == .emptyEmail
                        ? "merge.skipped.reason_empty"
                        : "merge.skipped.reason_invalid"

                    HStack(spacing: PlumeMetrics.space2) {
                        Text(MailMergeL10n.format("merge.skipped.row_fmt", localeCode: localeCode, Int64(row.rowNumber)))
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkSecondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(palette.surfaceCard))
                            .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1))
                            .fixedSize()

                        if isEmptyValue {
                            Text(MailMergeL10n.string("merge.skipped.empty_value", localeCode: localeCode))
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(palette.inkTertiary)
                                .lineLimit(1)
                        } else {
                            Text(trimmedRaw)
                                .font(.system(size: 11.5, design: .monospaced))
                                .foregroundStyle(palette.inkPrimary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }

                        Spacer(minLength: 4)

                        Text(MailMergeL10n.string(reasonKey, localeCode: localeCode))
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.accentDanger)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(palette.accentDangerSoft))
                            .fixedSize()
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.surfaceSubtle.opacity(0.65)))
                }
            }
        }
    }
}

/// Compact segmented control switching between raw template text and rendered HTML preview.
struct ComposeMailMergePreviewModePicker: View {
    @Binding var showRenderedHTML: Bool
    let localeCode: String

    var body: some View {
        Picker("", selection: $showRenderedHTML) {
            Text(MailMergeL10n.string("merge.preview.mode_source", localeCode: localeCode))
                .tag(false)
            Text(MailMergeL10n.string("merge.preview.mode_rendered", localeCode: localeCode))
                .tag(true)
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .controlSize(.mini)
        .frame(width: 136)
        .help(MailMergeL10n.string("merge.preview.mode_toggle_help", localeCode: localeCode))
    }
}

/// Recipient preview body renderer supporting plain/source text and sandboxed HTML preview in Markdown mode.
struct ComposeMailMergePreviewBodyView: View {
    let textBody: String
    let isMarkdown: Bool
    let showRenderedHTML: Bool
    let dispatchVisible: Bool
    let localeCode: String

    @Environment(\.plumePalette) private var palette

    private var isBodyEmpty: Bool {
        textBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        if isMarkdown && showRenderedHTML && !isBodyEmpty {
            let previewShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
            ComposeMarkdownPreviewView(markdown: textBody, localeCode: localeCode)
                .clipShape(previewShape)
                .overlay(previewShape.strokeBorder(palette.borderSubtle, lineWidth: 1))
                .frame(minHeight: dispatchVisible ? 110 : 160, maxHeight: dispatchVisible ? 200 : .infinity)
        } else {
            ScrollView(.vertical) {
                if isBodyEmpty {
                    Text(MailMergeL10n.string("merge.preview.empty_body", localeCode: localeCode))
                        .plumeFont(PlumeTypography.callout)
                        .foregroundStyle(palette.inkTertiary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    Text(textBody)
                        .plumeFont(PlumeTypography.body)
                        .foregroundStyle(palette.inkPrimary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .frame(maxHeight: dispatchVisible ? 155 : .infinity)
        }
    }
}

private struct MailMergeDiagnosticsBadgePill: View {
    let text: String
    let foreground: Color
    let background: Color
    let borderColor: Color
    let isOpen: Bool

    var body: some View {
        HStack(spacing: 4) {
            Text(text)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(foreground)
            Image(systemName: isOpen ? "chevron.up" : "chevron.down")
                .font(.system(size: 8.5, weight: .semibold))
                .foregroundStyle(foreground.opacity(0.85))
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 2.5)
        .background(Capsule().fill(background))
        .overlay(Capsule().strokeBorder(borderColor, lineWidth: 1))
        .contentShape(Capsule())
    }
}

private struct MailMergeDiagnosticsPopoverShell<Content: View>: View {
    let title: String
    let systemImage: String
    let accentColor: Color
    let totalCount: Int
    let localeCode: String
    @ViewBuilder let content: () -> Content

    @Environment(\.plumePalette) private var palette

    var body: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: 6) {
                Image(systemName: systemImage)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(accentColor)
                Text(title)
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                Spacer()
            }

            Divider().overlay(palette.borderSubtle)

            ScrollView(.vertical) {
                LazyVStack(alignment: .leading, spacing: 5) {
                    content()
                }
            }
            .frame(maxHeight: 240)

            if totalCount > skippedRowsDisplayCap {
                Text(
                    MailMergeL10n.format(
                        "merge.skipped.more_fmt",
                        localeCode: localeCode,
                        Int64(totalCount - skippedRowsDisplayCap)
                    )
                )
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        .padding(PlumeMetrics.space3)
        .frame(width: 340)
        .background(palette.surfaceCard)
    }
}
