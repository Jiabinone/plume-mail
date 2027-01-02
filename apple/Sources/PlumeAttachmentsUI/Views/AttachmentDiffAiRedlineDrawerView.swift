import PlumeAppCore
import PlumeAttachmentsKit
import PlumeModels
import SwiftUI

/// Collapsible Atelier drawer inside `AttachmentVersionDiffSheetView` displaying the
/// AI Semantic Redline Audit, numeric deltas strip, jumpable clause findings, and Sign-Off CTA.
package struct AttachmentDiffAiRedlineDrawerView: View {
    @Bindable package var store: AppStore
    package let report: AttachmentDiffAiReport?
    package let isLoading: Bool
    package let isFromCache: Bool
    package let errorMessage: String?
    @Binding package var targetLanguage: TranslationTargetLanguage
    package let onRefresh: () -> Void
    package let onCopyMarkdown: () -> Void
    package let onOpenSignOff: () -> Void
    package let onJumpToChange: (AttachmentDiffSemanticChange) -> Void
    package let onCollapse: () -> Void
    package let onOpenAiSettings: () -> Void

    @Environment(\.plumePalette) private var palette

    private var localeCode: String { store.effectiveLocaleCode }
    private var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode }
    private var isAiLive: Bool { store.settings.ai.enabled }

    package var body: some View {
        VStack(spacing: 0) {
            topControlBar
            Divider().overlay(palette.borderSubtle)
            drawerBody
                .frame(maxHeight: 230)
        }
        .background(palette.surfaceCard)
    }

    // MARK: - Top Bar

    private var topControlBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            HStack(spacing: 5) {
                Image(systemName: "sparkles")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
                Text(l("diff_ai.drawer.title"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
            }

            if let report {
                riskBadge(report.overallRisk)
                statusBadge(for: report)
            }

            Spacer(minLength: PlumeMetrics.space1)

            Picker("", selection: $targetLanguage) {
                ForEach(TranslationTargetLanguage.allCases) { lang in
                    Text(lang.nativeName).tag(lang)
                }
            }
            .labelsHidden()
            .controlSize(.small)
            .frame(width: 96)
            .help(l("diff_ai.drawer.language_label"))

            Button(action: onRefresh) {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 11, weight: .semibold))
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(isLoading)
            .help(l("diff_ai.drawer.refresh_help"))

            Button(action: onCopyMarkdown) {
                Label(l("diff_ai.drawer.copy_md"), systemImage: "doc.on.doc")
                    .lineLimit(1)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(report == nil || isLoading)
            .help(l("diff_ai.drawer.copy_md_help"))

            Button(action: onOpenSignOff) {
                HStack(spacing: 4) {
                    Image(systemName: "envelope.badge.shield.half.filled")
                        .font(.system(size: 10.5, weight: .semibold))
                    Text(l("diff_ai.drawer.draft_signoff"))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .lineLimit(1)
                }
                .foregroundStyle(palette.inkOnAccent)
                .padding(.horizontal, 10)
                .padding(.vertical, 4.5)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAi))
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
            .fixedSize(horizontal: true, vertical: false)
            .disabled(report == nil || isLoading)

            PlumeIconButton(
                systemImage: "xmark",
                size: 22,
                iconSize: 10,
                helpText: l("diff_ai.drawer.collapse_help"),
                accessibilityLabelText: l("diff_ai.drawer.collapse_help"),
                action: onCollapse
            )
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, 7)
        .background(palette.canvasList)
    }

    // MARK: - Body

    @ViewBuilder
    private var drawerBody: some View {
        if isLoading {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text(l("diff_ai.drawer.loading"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                Spacer()
            }
            .padding(PlumeMetrics.space3)
        } else if let errorMessage {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(palette.accentDanger)
                Text(errorMessage)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.accentDanger)
                    .lineLimit(2)
                Spacer()
                Button(l("diff_ai.drawer.retry"), action: onRefresh)
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            }
            .padding(PlumeMetrics.space3)
        } else if let report {
            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                    if report.isHeuristicFallback && !isDemoActive && !isAiLive {
                        heuristicBanner
                    }

                    summaryCard(report)

                    if !report.numericDeltas.isEmpty {
                        numericDeltasStrip(report.numericDeltas)
                    }

                    semanticChangesSection(report.changes)
                }
                .padding(PlumeMetrics.space3)
            }
        } else {
            HStack {
                Text(l("diff_ai.drawer.empty"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                Spacer()
            }
            .padding(PlumeMetrics.space3)
        }
    }

    private var heuristicBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "cpu")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(palette.accentWarning)
            Text(l("diff_ai.heuristic.notice"))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkPrimary)
            Spacer()
            Button(l("diff_ai.heuristic.open_settings"), action: onOpenAiSettings)
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .foregroundStyle(palette.accentPrimary)
                .buttonStyle(.plain)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentWarningSoft))
    }

    private func summaryCard(_ report: AttachmentDiffAiReport) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(report.executiveHeadline)
                .plumeFont(PlumeTypography.callout)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkPrimary)
                .textSelection(.enabled)
            Text(report.executiveSummary)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.canvasDetail))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func numericDeltasStrip(_ deltas: [AttachmentDiffNumericDelta]) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(l("diff_ai.drawer.deltas_heading"))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkTertiary)
                .textCase(.uppercase)

            AttachmentFlowLayout(horizontalSpacing: 7, verticalSpacing: 6) {
                ForEach(deltas) { delta in
                    let (fg, bg) = riskColors(delta.riskLevel)
                    HStack(spacing: 6) {
                        Text(delta.label)
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.medium)
                            .foregroundStyle(palette.inkSecondary)
                        Text("\(delta.beforeValue) → \(delta.afterValue)")
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .foregroundStyle(palette.inkPrimary)
                        if !delta.deltaSummary.isEmpty {
                            Text(delta.deltaSummary)
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .foregroundStyle(fg)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1.5)
                                .background(Capsule().fill(bg))
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4.5)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.canvasDetail))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(fg.opacity(0.28), lineWidth: 1))
                }
            }
        }
    }

    private func semanticChangesSection(_ changes: [AttachmentDiffSemanticChange]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(lf("diff_ai.drawer.changes_heading", Int64(changes.count)))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkTertiary)
                .textCase(.uppercase)

            if changes.isEmpty {
                Text(l("diff_ai.drawer.no_changes"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
            } else {
                ForEach(changes) { change in
                    semanticChangeCard(change)
                }
            }
        }
    }

    private func semanticChangeCard(_ change: AttachmentDiffSemanticChange) -> some View {
        let (fg, bg) = riskColors(change.riskLevel)
        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Image(systemName: change.category.sfSymbolName)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(fg)
                Text(change.title)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                Text(l(change.category.l10nKey))
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(palette.inkSecondary)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1.5)
                    .background(Capsule().fill(palette.surfaceSubtle))
                riskBadge(change.riskLevel)
                Spacer(minLength: 4)
                jumpButton(for: change)
            }

            if !change.oldExcerpt.isEmpty || !change.newExcerpt.isEmpty {
                HStack(alignment: .top, spacing: 8) {
                    excerptChip(label: l("diff_ai.drawer.original_label"), text: change.oldExcerpt, tint: palette.accentDanger, bg: palette.accentDangerSoft)
                    excerptChip(label: l("diff_ai.drawer.revised_label"), text: change.newExcerpt, tint: palette.accentSuccess, bg: palette.accentSuccessSoft)
                }
            }

            Text(change.bilingualExplanation)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)

            if !change.recommendedAction.isEmpty {
                HStack(alignment: .top, spacing: 4) {
                    Text(l("diff_ai.drawer.recommended_label"))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.accentAi)
                    Text(change.recommendedAction)
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(9)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.canvasDetail))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(bg.opacity(0.95), lineWidth: 1))
    }

    private func excerptChip(label: String, text: String, tint: Color, bg: Color) -> some View {
        HStack(alignment: .top, spacing: 4) {
            Text(label)
                .font(.system(size: 9.5, weight: .bold))
                .foregroundStyle(tint)
                .padding(.horizontal, 4)
                .padding(.vertical, 1)
                .background(Capsule().fill(bg))
            Text(text.isEmpty ? "—" : text)
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(2)
                .textSelection(.enabled)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func jumpButton(for change: AttachmentDiffSemanticChange) -> some View {
        let labelText: String = if let row = change.targetCsvRowIndex {
            lf("diff_ai.drawer.jump_row", Int64(row))
        } else if let line = change.targetLineIndex {
            lf("diff_ai.drawer.jump_line", Int64(line + 1))
        } else {
            l("diff_ai.drawer.jump_change")
        }

        return Button { onJumpToChange(change) } label: {
            HStack(spacing: 3) {
                Image(systemName: "arrow.turn.down.right")
                    .font(.system(size: 9.5, weight: .semibold))
                Text(labelText)
                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
            }
            .foregroundStyle(palette.accentPrimary)
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(Capsule().fill(palette.accentPrimarySoft))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Badges & Helpers

    private func riskBadge(_ level: AttachmentDiffRiskLevel) -> some View {
        let (fg, bg) = riskColors(level)
        return HStack(spacing: 3) {
            Image(systemName: level.sfSymbolName).font(.system(size: 9, weight: .semibold))
            Text(l(level.l10nKey)).font(.system(size: 10, weight: .semibold))
        }
        .foregroundStyle(fg)
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(Capsule().fill(bg))
        .fixedSize(horizontal: true, vertical: false)
    }

    @ViewBuilder
    private func statusBadge(for report: AttachmentDiffAiReport) -> some View {
        if isFromCache {
            pill(l("diff_ai.badge.cached"), fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
        } else if isDemoActive && !report.isHeuristicFallback {
            pill(l("diff_ai.badge.demo"), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
        } else if report.isHeuristicFallback {
            pill(l("diff_ai.badge.heuristic"), fg: palette.accentWarning, bg: palette.accentWarningSoft)
        } else {
            pill(l("diff_ai.badge.live"), fg: palette.accentAi, bg: palette.accentAiSoft)
        }
    }

    private func pill(_ title: String, fg: Color, bg: Color) -> some View {
        Text(title)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(fg)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule().fill(bg))
            .fixedSize(horizontal: true, vertical: false)
    }

    private func riskColors(_ level: AttachmentDiffRiskLevel) -> (Color, Color) {
        switch level {
        case .low: (palette.accentSuccess, palette.accentSuccessSoft)
        case .medium: (palette.accentWarning, palette.accentWarningSoft)
        case .high: (palette.accentDanger, palette.accentDangerSoft)
        case .critical: (palette.accentDanger, palette.accentDangerSoft)
        }
    }

    private func l(_ key: String) -> String { AttachmentDiffAiL10n.string(key, localeCode: localeCode) }
    private func lf(_ key: String, _ args: CVarArg...) -> String {
        String(format: AttachmentDiffAiL10n.string(key, localeCode: localeCode), locale: Locale(identifier: localeCode), arguments: args)
    }
}
