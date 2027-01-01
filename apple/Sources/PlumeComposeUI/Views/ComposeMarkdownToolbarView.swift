import PlumeModels
import PlumeAppCore
import PlumeComposeKit
import SwiftUI

package struct ComposeMarkdownToolbarView: View {
    @Binding package var mode: ComposeFormatMode
    @Binding package var previewLayout: ComposePreviewLayout
    package let localeCode: String
    package var showDemoSampleButton: Bool = false
    package var clarityReport: ComposeClarityReport? = nil
    package var canUndoAutoBreak: Bool = false
    package var deliverabilityReport: ComposeDeliverabilityReport? = nil
    package var canUndoDeliverabilitySubjectFix: Bool = false
    package var isDemoMode: Bool = false
    package let onModeChanged: (ComposeFormatMode) -> Void
    package let onFormattingAction: (MarkdownFormattingAction) -> Void
    package var onInsertDemoSample: (() -> Void)? = nil
    package var onAutoBreakParagraphs: (() -> Void)? = nil
    package var onUndoAutoBreak: (() -> Void)? = nil
    package var onNormalizeDeliverabilitySubject: (() -> Void)? = nil
    package var onUndoDeliverabilitySubjectFix: (() -> Void)? = nil
    package var onLoadDeliverabilityDemoSample: (() -> Void)? = nil
    package var onOpenTableStudio: (() -> Void)? = nil

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion


    package init(
        mode: Binding<ComposeFormatMode>,
        previewLayout: Binding<ComposePreviewLayout>,
        localeCode: String,
        showDemoSampleButton: Bool = false,
        clarityReport: ComposeClarityReport? = nil,
        canUndoAutoBreak: Bool = false,
        deliverabilityReport: ComposeDeliverabilityReport? = nil,
        canUndoDeliverabilitySubjectFix: Bool = false,
        isDemoMode: Bool = false,
        onModeChanged: @escaping (ComposeFormatMode) -> Void,
        onFormattingAction: @escaping (MarkdownFormattingAction) -> Void,
        onInsertDemoSample: (() -> Void)? = nil,
        onAutoBreakParagraphs: (() -> Void)? = nil,
        onUndoAutoBreak: (() -> Void)? = nil,
        onNormalizeDeliverabilitySubject: (() -> Void)? = nil,
        onUndoDeliverabilitySubjectFix: (() -> Void)? = nil,
        onLoadDeliverabilityDemoSample: (() -> Void)? = nil,
        onOpenTableStudio: (() -> Void)? = nil
    ) {
        self._mode = mode
        self._previewLayout = previewLayout
        self.localeCode = localeCode
        self.showDemoSampleButton = showDemoSampleButton
        self.clarityReport = clarityReport
        self.canUndoAutoBreak = canUndoAutoBreak
        self.deliverabilityReport = deliverabilityReport
        self.canUndoDeliverabilitySubjectFix = canUndoDeliverabilitySubjectFix
        self.isDemoMode = isDemoMode
        self.onModeChanged = onModeChanged
        self.onFormattingAction = onFormattingAction
        self.onInsertDemoSample = onInsertDemoSample
        self.onAutoBreakParagraphs = onAutoBreakParagraphs
        self.onUndoAutoBreak = onUndoAutoBreak
        self.onNormalizeDeliverabilitySubject = onNormalizeDeliverabilitySubject
        self.onUndoDeliverabilitySubjectFix = onUndoDeliverabilitySubjectFix
        self.onLoadDeliverabilityDemoSample = onLoadDeliverabilityDemoSample
        self.onOpenTableStudio = onOpenTableStudio
    }
    package var body: some View {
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

                    if let onOpenTableStudio {
                        Rectangle()
                            .fill(palette.borderSubtle)
                            .frame(width: 1, height: 14)
                            .padding(.horizontal, 2)

                        PlumeIconButton(
                            systemImage: "tablecells",
                            size: 24,
                            iconSize: 11,
                            helpText: ComposeTableStudioL10n.string("table_studio.toolbar.help", localeCode: localeCode),
                            accessibilityLabelText: ComposeTableStudioL10n.string("table_studio.toolbar.button", localeCode: localeCode)
                        ) {
                            onOpenTableStudio()
                        }
                    }
                }

                Spacer(minLength: 4)

                if clarityReport != nil || visibleDeliverabilityReport != nil {
                    ViewThatFits(in: .horizontal) {
                        markdownTrailingControls(
                            showDemo: showDemoSampleButton,
                            compactLayout: false,
                            clarityReport: clarityReport,
                            compactClarity: false,
                            deliverabilityReport: visibleDeliverabilityReport,
                            compactDeliverability: false
                        )
                        markdownTrailingControls(
                            showDemo: showDemoSampleButton,
                            compactLayout: false,
                            clarityReport: clarityReport,
                            compactClarity: true,
                            deliverabilityReport: visibleDeliverabilityReport,
                            compactDeliverability: false
                        )
                        markdownTrailingControls(
                            showDemo: showDemoSampleButton,
                            compactLayout: false,
                            clarityReport: clarityReport,
                            compactClarity: true,
                            deliverabilityReport: visibleDeliverabilityReport,
                            compactDeliverability: true
                        )
                        markdownTrailingControls(
                            showDemo: false,
                            compactLayout: false,
                            clarityReport: clarityReport,
                            compactClarity: true,
                            deliverabilityReport: visibleDeliverabilityReport,
                            compactDeliverability: true
                        )
                        markdownTrailingControls(
                            showDemo: false,
                            compactLayout: true,
                            clarityReport: clarityReport,
                            compactClarity: true,
                            deliverabilityReport: visibleDeliverabilityReport,
                            compactDeliverability: true
                        )
                    }
                } else {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: PlumeMetrics.space2) {
                            if showDemoSampleButton, let onInsertDemoSample {
                                demoSampleButton(action: onInsertDemoSample)
                            }
                            layoutSegmentedControl(compact: false)
                        }
                        layoutSegmentedControl(compact: false)
                        layoutSegmentedControl(compact: true)
                    }
                }
            } else {
                if let onOpenTableStudio {
                    Rectangle()
                        .fill(palette.borderSubtle)
                        .frame(width: 1, height: 16)

                    tableStudioButton(action: onOpenTableStudio)
                }

                Spacer(minLength: 4)

                if clarityReport != nil || visibleDeliverabilityReport != nil {
                    ViewThatFits(in: .horizontal) {
                        plainTrailingControls(
                            clarityReport: clarityReport,
                            compactClarity: false,
                            deliverabilityReport: visibleDeliverabilityReport,
                            compactDeliverability: false
                        )
                        plainTrailingControls(
                            clarityReport: clarityReport,
                            compactClarity: false,
                            deliverabilityReport: visibleDeliverabilityReport,
                            compactDeliverability: true
                        )
                        plainTrailingControls(
                            clarityReport: clarityReport,
                            compactClarity: true,
                            deliverabilityReport: visibleDeliverabilityReport,
                            compactDeliverability: true
                        )
                    }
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

    private func layoutSegmentedControl(compact: Bool = false) -> some View {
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
                    Group {
                        if compact {
                            Image(systemName: layoutSymbol(layout))
                                .font(.system(size: 10.5, weight: .semibold))
                        } else {
                            Text(title)
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(isSelected ? .semibold : .medium)
                                .lineLimit(1)
                        }
                    }
                    .foregroundStyle(isSelected ? palette.inkPrimary : palette.inkSecondary)
                    .padding(.horizontal, compact ? 6.5 : 7.5)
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
                .help(title)
                .accessibilityLabel(title)
            }
        }
        .padding(2)
        .background(containerShape.fill(palette.surfaceSubtle))
        .overlay(containerShape.strokeBorder(palette.borderSubtle, lineWidth: 1))
        .help(ComposeMarkdownL10n.string("compose.markdown.layout.help", localeCode: localeCode))
    }

    private func layoutSymbol(_ layout: ComposePreviewLayout) -> String {
        switch layout {
        case .edit: "pencil"
        case .split: "rectangle.split.2x1"
        case .preview: "eye"
        }
    }

    private var visibleDeliverabilityReport: ComposeDeliverabilityReport? {
        guard let deliverabilityReport, deliverabilityReport.grade != .empty else {
            return nil
        }
        return deliverabilityReport
    }

    private func markdownTrailingControls(
        showDemo: Bool,
        compactLayout: Bool,
        clarityReport: ComposeClarityReport?,
        compactClarity: Bool,
        deliverabilityReport: ComposeDeliverabilityReport?,
        compactDeliverability: Bool
    ) -> some View {
        HStack(spacing: compactLayout ? 5 : PlumeMetrics.space2) {
            if showDemo, let onInsertDemoSample {
                demoSampleButton(action: onInsertDemoSample)
            }

            layoutSegmentedControl(compact: compactLayout)

            if let clarityReport {
                clarityPill(report: clarityReport, compact: compactClarity)
            }

            if let deliverabilityReport {
                deliverabilityPill(report: deliverabilityReport, compact: compactDeliverability)
            }
        }
    }

    private func plainTrailingControls(
        clarityReport: ComposeClarityReport?,
        compactClarity: Bool,
        deliverabilityReport: ComposeDeliverabilityReport?,
        compactDeliverability: Bool
    ) -> some View {
        HStack(spacing: PlumeMetrics.space2) {
            if let clarityReport {
                clarityPill(report: clarityReport, compact: compactClarity)
            }

            if let deliverabilityReport {
                deliverabilityPill(report: deliverabilityReport, compact: compactDeliverability)
            }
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

    private func deliverabilityPill(report: ComposeDeliverabilityReport, compact: Bool) -> some View {
        ComposeDeliverabilityPillButton(
            report: report,
            localeCode: localeCode,
            compact: compact,
            canUndoSubjectFix: canUndoDeliverabilitySubjectFix,
            isDemoMode: isDemoMode,
            onNormalizeSubject: onNormalizeDeliverabilitySubject,
            onUndoSubjectFix: onUndoDeliverabilitySubjectFix,
            onLoadDemoSample: onLoadDeliverabilityDemoSample
        )
    }

    private func tableStudioButton(action: @escaping () -> Void) -> some View {
        let pillShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
        return Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: "tablecells")
                    .font(.system(size: 10, weight: .medium))
                Text(ComposeTableStudioL10n.string("table_studio.toolbar.button", localeCode: localeCode))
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
        .help(ComposeTableStudioL10n.string("table_studio.toolbar.help", localeCode: localeCode))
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
