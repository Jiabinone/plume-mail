import PlumeModels
import SwiftUI

extension MessageDetailView {
    // MARK: - Smart Reader Outline & Reading Time

    func effectiveHtmlBody(for detail: MessageDetail) -> String? {
        if store.isDemoMode || store.launchDemoMode,
           let demoHtml = ReaderOutlineDemoData.demoHtmlBody(
               for: detail.summary.id,
               localeCode: store.effectiveLocaleCode
           ) {
            return demoHtml
        }
        return detail.sanitizedHtml
    }

    func readerOutlineSummary(for detail: MessageDetail, effectiveHtml: String?) -> ReaderOutlineSummary {
        ReaderOutlineExtractor.analyze(
            sanitizedHtml: effectiveHtml,
            bodyText: detail.textBody
        )
    }

    @ViewBuilder
    func readerOutlineStrip(
        _ detail: MessageDetail,
        showingHtmlBody: Bool,
        effectiveHtml: String?
    ) -> some View {
        if !isDraftDetail(detail) {
            let summary = readerOutlineSummary(for: detail, effectiveHtml: effectiveHtml)
            if summary.shouldDisplay {
                let localeCode = store.effectiveLocaleCode
                let label = ReaderOutlineL10n.pillLabel(for: summary, localeCode: localeCode)
                let helpText = ReaderOutlineL10n.string("reader_outline.pill.help", localeCode: localeCode)
                let a11yLabel = ReaderOutlineL10n.string("reader_outline.pill.accessibility", localeCode: localeCode)

                HStack(spacing: 0) {
                    Button {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                            showReaderOutlinePopover.toggle()
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: summary.headings.isEmpty ? "clock" : "list.bullet.indent")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(showReaderOutlinePopover ? palette.accentPrimary : palette.inkSecondary)

                            Text(label)
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(.medium)
                                .monospacedDigit()
                                .foregroundStyle(showReaderOutlinePopover ? palette.accentPrimary : palette.inkSecondary)
                                .lineLimit(1)

                            Image(systemName: "chevron.down")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(showReaderOutlinePopover ? palette.accentPrimary : palette.inkTertiary)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4.5)
                        .background(
                            Capsule()
                                .fill(showReaderOutlinePopover ? palette.accentPrimarySoft : palette.surfaceSubtle)
                        )
                        .overlay(
                            Capsule()
                                .strokeBorder(
                                    showReaderOutlinePopover
                                        ? palette.accentPrimary.opacity(palette.isDark ? 0.36 : 0.28)
                                        : palette.borderSubtle,
                                    lineWidth: 1
                                )
                        )
                    }
                    .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
                    .focusEffectDisabled()
                    .help(helpText)
                    .accessibilityLabel("\(a11yLabel): \(label)")
                    .popover(isPresented: $showReaderOutlinePopover, arrowEdge: .bottom) {
                        ReaderOutlinePopoverView(
                            summary: summary,
                            localeCode: localeCode,
                            canJumpToAnchor: showingHtmlBody && summary.hasNavigableAnchors
                        ) { heading in
                            showReaderOutlinePopover = false
                            let nextNonce = (outlineScrollTarget?.nonce ?? 0) + 1
                            outlineScrollTarget = (heading.anchorId, nextNonce)
                        }
                    }

                    Spacer(minLength: 0)
                }
                .padding(.horizontal, PlumeMetrics.space6)
                .padding(.bottom, PlumeMetrics.space3)
                .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
            }
        }
    }
}
