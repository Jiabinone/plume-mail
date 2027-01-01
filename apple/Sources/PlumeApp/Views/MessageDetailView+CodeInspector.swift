import PlumeModels
import PlumeAppCore
import PlumeReaderUI
import PlumeReaderKit
import SwiftUI

extension MessageDetailView {
    // MARK: - Reader Code, JSON, Diff & Stack-Trace Inspector

    func extractedCodeBlocks(for detail: MessageDetail, effectiveHtml: String?) -> [ExtractedCodeBlock] {
        let extracted = CodeInspectorEngine.extract(
            textBody: detail.textBody,
            htmlBody: effectiveHtml
        )
        if !extracted.isEmpty {
            return extracted
        }
        guard store.isDemoMode || store.launchDemoMode else { return [] }
        let forceOverride = ProcessInfo.processInfo.environment["PLUME_DEMO_CODE_INSPECTOR"] == "1"
        return CodeInspectorEngine.demoBlocksIfApplicable(
            messageId: detail.summary.id,
            subject: detail.summary.subject,
            senderAddress: detail.summary.from.address,
            localeCode: store.effectiveLocaleCode,
            forceOverride: forceOverride
        )
    }

    @ViewBuilder
    func codeInspectorStrip(_ detail: MessageDetail, effectiveHtml: String?) -> some View {
        if !isDraftDetail(detail) {
            let blocks = extractedCodeBlocks(for: detail, effectiveHtml: effectiveHtml)
            if !blocks.isEmpty {
                let localeCode = store.effectiveLocaleCode
                let summary = CodeBlockSummary(blocks: blocks)
                let label = CodeInspectorL10n.pillLabel(summary: summary, localeCode: localeCode)
                let linesLabel = CodeInspectorL10n.format(
                    "code_inspector.pill.lines",
                    localeCode: localeCode,
                    Int64(summary.totalLines)
                )
                let helpText = CodeInspectorL10n.string("code_inspector.pill.help", localeCode: localeCode)
                let a11yLabel = CodeInspectorL10n.string("code_inspector.pill.accessibility", localeCode: localeCode)
                let accentColor = summary.hasErrors ? palette.accentDanger : palette.accentPrimary
                let softFill = summary.hasErrors ? palette.accentDangerSoft : palette.accentPrimarySoft
                let iconName = summary.hasErrors
                    ? "exclamationmark.triangle.fill"
                    : "chevron.left.forwardslash.chevron.right"

                HStack(spacing: PlumeMetrics.space2) {
                    Button {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                            showCodeInspectorSheet = true
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: iconName)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(
                                    (showCodeInspectorSheet || summary.hasErrors)
                                        ? accentColor
                                        : palette.inkSecondary
                                )

                            Text(label)
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(.medium)
                                .monospacedDigit()
                                .foregroundStyle(
                                    showCodeInspectorSheet ? accentColor : palette.inkSecondary
                                )
                                .lineLimit(1)

                            Text(linesLabel)
                                .plumeFont(PlumeTypography.timestamp)
                                .monospacedDigit()
                                .foregroundStyle(palette.inkTertiary)

                            Image(systemName: "chevron.right")
                                .font(.system(size: 8.5, weight: .semibold))
                                .foregroundStyle(
                                    showCodeInspectorSheet ? accentColor : palette.inkTertiary
                                )
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4.5)
                        .background(
                            Capsule().fill(
                                showCodeInspectorSheet
                                    ? softFill
                                    : (summary.hasErrors ? palette.accentDangerSoft.opacity(0.65) : palette.surfaceSubtle)
                            )
                        )
                        .overlay(
                            Capsule().strokeBorder(
                                (showCodeInspectorSheet || summary.hasErrors)
                                    ? accentColor.opacity(palette.isDark ? 0.36 : 0.28)
                                    : palette.borderSubtle,
                                lineWidth: 1
                            )
                        )
                    }
                    .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
                    .focusEffectDisabled()
                    .help(helpText)
                    .accessibilityLabel("\(a11yLabel): \(label)")

                    Spacer(minLength: 0)
                }
                .padding(.horizontal, PlumeMetrics.space6)
                .padding(.bottom, PlumeMetrics.space3)
                .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
            }
        }
    }

    @ViewBuilder
    func codeInspectorSheetContent(_ detail: MessageDetail, effectiveHtml: String?) -> some View {
        let blocks = extractedCodeBlocks(for: detail, effectiveHtml: effectiveHtml)
        CodeInspectorSheetView(
            blocks: blocks,
            subject: detail.summary.subject,
            localeCode: store.effectiveLocaleCode
        )
    }
}
