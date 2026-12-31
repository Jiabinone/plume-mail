import PlumeModels
import SwiftUI

struct ComposeMarkdownToolbarView: View {
    @Binding var mode: ComposeFormatMode
    @Binding var previewLayout: ComposePreviewLayout
    let localeCode: String
    var showDemoSampleButton: Bool = false
    var clarityReport: ComposeClarityReport? = nil
    var canUndoAutoBreak: Bool = false
    let onModeChanged: (ComposeFormatMode) -> Void
    let onFormattingAction: (MarkdownFormattingAction) -> Void
    var onInsertDemoSample: (() -> Void)? = nil
    var onAutoBreakParagraphs: (() -> Void)? = nil
    var onUndoAutoBreak: (() -> Void)? = nil

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: PlumeMetrics.space2) {
            modeSwitcher

            if mode == .markdown {
                Rectangle()
                    .fill(palette.borderSubtle)
                    .frame(width: 1, height: 16)

                HStack(spacing: 2) {
                    ForEach(MarkdownFormattingAction.allCases) { action in
                        PlumeIconButton(
                            systemImage: action.sfSymbol,
                            size: 24,
                            iconSize: 11,
                            helpText: helpText(for: action),
                            accessibilityLabelText: labelText(for: action)
                        ) {
                            onFormattingAction(action)
                        }
                    }
                }

                Spacer(minLength: 4)

                if let clarityReport {
                    ViewThatFits(in: .horizontal) {
                        markdownTrailingControls(clarityReport: clarityReport, compactClarity: false)
                        markdownTrailingControls(clarityReport: clarityReport, compactClarity: true)
                    }
                } else {
                    if showDemoSampleButton, let onInsertDemoSample {
                        demoSampleButton(action: onInsertDemoSample)
                    }

                    layoutSegmentedControl
                }
            } else {
                Spacer(minLength: 4)

                if let clarityReport {
                    clarityPill(report: clarityReport, compact: false)
                }
            }
        }
        .padding(.horizontal, PlumeMetrics.space5)
        .padding(.vertical, 6)
        .background(palette.canvasList)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(palette.borderSubtle)
                .frame(height: 1)
        }
    }

    private var modeSwitcher: some View {
        let containerShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
        let segmentShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)

        return HStack(spacing: 2) {
            ForEach(ComposeFormatMode.allCases) { item in
                let isSelected = mode == item
                let title = ComposeMarkdownL10n.string(
                    item == .plain ? "compose.markdown.mode.plain" : "compose.markdown.mode.markdown",
                    localeCode: localeCode
                )
                Button {
                    guard mode != item else { return }
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        mode = item
                    }
                    onModeChanged(item)
                } label: {
                    HStack(spacing: 4) {
                        if item == .markdown {
                            Image(systemName: "textformat")
                                .font(.system(size: 10, weight: .semibold))
                        }
                        Text(title)
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(isSelected ? .semibold : .medium)
                            .lineLimit(1)
                    }
                    .foregroundStyle(
                        isSelected
                            ? (item == .markdown ? palette.accentPrimary : palette.inkPrimary)
                            : palette.inkSecondary
                    )
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3.5)
                    .background(
                        segmentShape.fill(
                            isSelected
                                ? (item == .markdown
                                    ? palette.accentPrimarySoft
                                    : (palette.isDark ? palette.surfaceCard : palette.surfaceCardElevated))
                                : Color.clear
                        )
                    )
                    .overlay(
                        segmentShape.strokeBorder(
                            isSelected
                                ? (item == .markdown
                                    ? palette.accentPrimary.opacity(palette.isDark ? 0.36 : 0.28)
                                    : palette.borderStrong.opacity(0.65))
                                : Color.clear,
                            lineWidth: 1
                        )
                    )
                    .contentShape(segmentShape)
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
                .focusEffectDisabled()
                .fixedSize()
            }
        }
        .padding(2)
        .background(containerShape.fill(palette.surfaceSubtle))
        .overlay(containerShape.strokeBorder(palette.borderSubtle, lineWidth: 1))
        .help(ComposeMarkdownL10n.string("compose.markdown.mode.help", localeCode: localeCode))
    }

    private var layoutSegmentedControl: some View {
        let containerShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
        let segmentShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)

        return HStack(spacing: 2) {
            ForEach(ComposePreviewLayout.allCases) { layout in
                let isSelected = previewLayout == layout
                let title = layoutLabel(layout)
                Button {
                    guard previewLayout != layout else { return }
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        previewLayout = layout
                    }
                } label: {
                    Text(title)
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(isSelected ? .semibold : .medium)
                        .lineLimit(1)
                        .foregroundStyle(isSelected ? palette.inkPrimary : palette.inkSecondary)
                        .padding(.horizontal, 7.5)
                        .padding(.vertical, 3.5)
                        .background(
                            segmentShape.fill(
                                isSelected
                                    ? (palette.isDark ? palette.surfaceCard : palette.surfaceCardElevated)
                                    : Color.clear
                            )
                        )
                        .overlay(
                            segmentShape.strokeBorder(
                                isSelected ? palette.borderStrong.opacity(0.65) : Color.clear,
                                lineWidth: 1
                            )
                        )
                        .contentShape(segmentShape)
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
                .focusEffectDisabled()
                .fixedSize()
            }
        }
        .padding(2)
        .background(containerShape.fill(palette.surfaceSubtle))
        .overlay(containerShape.strokeBorder(palette.borderSubtle, lineWidth: 1))
        .help(ComposeMarkdownL10n.string("compose.markdown.layout.help", localeCode: localeCode))
    }

    private func markdownTrailingControls(
        clarityReport: ComposeClarityReport,
        compactClarity: Bool
    ) -> some View {
        HStack(spacing: PlumeMetrics.space2) {
            if showDemoSampleButton, let onInsertDemoSample {
                demoSampleButton(action: onInsertDemoSample)
            }

            layoutSegmentedControl

            clarityPill(report: clarityReport, compact: compactClarity)
        }
    }

    private func clarityPill(report: ComposeClarityReport, compact: Bool) -> some View {
        ComposeClarityPillButton(
            report: report,
            localeCode: localeCode,
            compact: compact,
            canUndoAutoBreak: canUndoAutoBreak,
            onAutoBreakParagraphs: onAutoBreakParagraphs,
            onUndoAutoBreak: onUndoAutoBreak
        )
    }

    private func demoSampleButton(action: @escaping () -> Void) -> some View {
        let pillShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
        return Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: "doc.richtext")
                    .font(.system(size: 10, weight: .medium))
                Text(ComposeMarkdownL10n.string("compose.markdown.demo_sample.button", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .lineLimit(1)
            }
            .foregroundStyle(palette.inkSecondary)
            .padding(.horizontal, 7.5)
            .padding(.vertical, 3.5)
            .background(pillShape.fill(palette.surfaceSubtle))
            .overlay(pillShape.strokeBorder(palette.borderSubtle, lineWidth: 1))
            .contentShape(pillShape)
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
        .focusEffectDisabled()
        .fixedSize()
        .help(ComposeMarkdownL10n.string("compose.markdown.demo_sample.help", localeCode: localeCode))
    }

    private func layoutLabel(_ layout: ComposePreviewLayout) -> String {
        switch layout {
        case .edit:
            ComposeMarkdownL10n.string("compose.markdown.layout.edit", localeCode: localeCode)
        case .split:
            ComposeMarkdownL10n.string("compose.markdown.layout.split", localeCode: localeCode)
        case .preview:
            ComposeMarkdownL10n.string("compose.markdown.layout.preview", localeCode: localeCode)
        }
    }

    private func labelText(for action: MarkdownFormattingAction) -> String {
        switch action {
        case .bold: ComposeMarkdownL10n.string("compose.markdown.action.bold", localeCode: localeCode)
        case .italic: ComposeMarkdownL10n.string("compose.markdown.action.italic", localeCode: localeCode)
        case .code: ComposeMarkdownL10n.string("compose.markdown.action.code", localeCode: localeCode)
        case .link: ComposeMarkdownL10n.string("compose.markdown.action.link", localeCode: localeCode)
        case .bulletList: ComposeMarkdownL10n.string("compose.markdown.action.bullet_list", localeCode: localeCode)
        case .quote: ComposeMarkdownL10n.string("compose.markdown.action.quote", localeCode: localeCode)
        case .heading: ComposeMarkdownL10n.string("compose.markdown.action.heading", localeCode: localeCode)
        }
    }

    private func helpText(for action: MarkdownFormattingAction) -> String {
        switch action {
        case .bold: ComposeMarkdownL10n.string("compose.markdown.action.bold_help", localeCode: localeCode)
        case .italic: ComposeMarkdownL10n.string("compose.markdown.action.italic_help", localeCode: localeCode)
        case .code: ComposeMarkdownL10n.string("compose.markdown.action.code_help", localeCode: localeCode)
        case .link: ComposeMarkdownL10n.string("compose.markdown.action.link_help", localeCode: localeCode)
        case .bulletList: ComposeMarkdownL10n.string("compose.markdown.action.bullet_list_help", localeCode: localeCode)
        case .quote: ComposeMarkdownL10n.string("compose.markdown.action.quote_help", localeCode: localeCode)
        case .heading: ComposeMarkdownL10n.string("compose.markdown.action.heading_help", localeCode: localeCode)
        }
    }
}
