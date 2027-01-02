import AppKit
import PlumeAppCore
import PlumeComposeKit
import PlumeModels
import SwiftUI

/// Live streaming output panel, collapsible Responses API reasoning trace, word-level diff,
/// blind back-translation card, and Fact & Glossary Guard strip for span-level rewrites.
package struct ComposeSelectionRewriteDiffView: View {
    package enum CandidateDisplayMode: String, CaseIterable, Identifiable {
        case clean
        case diff
        package var id: String { rawValue }
    }

    package let localeCode: String
    package let selectedSpan: ComposeDraftSpan?
    package let snapshot: ComposeSelectionStreamSnapshot
    package let parsedResult: ComposeSelectionRewriteResult?
    package let isStreaming: Bool
    package let isReasoningActive: Bool
    package let onStop: () -> Void
    package let onRetry: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var displayMode: CandidateDisplayMode = .diff
    @State private var isReasoningExpanded: Bool = false
    @State private var copiedReasoning: Bool = false

    package init(
        localeCode: String,
        selectedSpan: ComposeDraftSpan?,
        snapshot: ComposeSelectionStreamSnapshot,
        parsedResult: ComposeSelectionRewriteResult?,
        isStreaming: Bool,
        isReasoningActive: Bool,
        onStop: @escaping () -> Void,
        onRetry: @escaping () -> Void
    ) {
        self.localeCode = localeCode
        self.selectedSpan = selectedSpan
        self.snapshot = snapshot
        self.parsedResult = parsedResult
        self.isStreaming = isStreaming
        self.isReasoningActive = isReasoningActive
        self.onStop = onStop
        self.onRetry = onRetry
    }

    private func l(_ key: String) -> String { ComposeSelectionRewriteL10n.string(key, localeCode: localeCode) }
    private func lf(_ key: String, _ args: CVarArg...) -> String {
        ComposeSelectionRewriteL10n.formatArgs(key, localeCode: localeCode, arguments: args)
    }

    private var hasStreamText: Bool { !snapshot.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private var hasReasoning: Bool { !snapshot.reasoningText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private var showTelemetryBar: Bool {
        isStreaming || hasStreamText || hasReasoning || snapshot.elapsedMs > 0 || snapshot.wasCanceled
    }

    package var body: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
            if showTelemetryBar { telemetryHudBar }
            if isReasoningActive || hasReasoning { reasoningTraceCard }
            if let err = snapshot.errorMessage, !err.isEmpty { errorCard(err) }

            if isStreaming {
                liveStreamingCard
            } else if let result = parsedResult {
                completedComparisonCard(result)
                if !result.backTranslation.isEmpty || !result.rationale.isEmpty {
                    backTranslationAndRationaleCard(result)
                }
                if !result.guardIssues.isEmpty {
                    guardIssuesStrip(result)
                }
            } else if hasStreamText {
                liveStreamingCard
            } else if snapshot.errorMessage == nil {
                emptyStateCard
            }
        }
    }

    // MARK: - Telemetry HUD & Reasoning Trace

    private var telemetryHudBar: some View {
        HStack(spacing: 8) {
            HStack(spacing: 5) {
                Circle().fill(statusColor).frame(width: 7, height: 7)
                Text(statusLabel).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(statusColor)
            }
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(statusColor.opacity(0.14)).clipShape(Capsule())

            if let ttftMs = snapshot.ttftMs {
                hudMetricPill(lf("sel_rw.stream.hud_ttft_fmt", Int64(ttftMs)), icon: "bolt.fill")
            }
            if snapshot.charsPerSecond > 0.5 {
                hudMetricPill(lf("sel_rw.stream.hud_speed_fmt", snapshot.charsPerSecond), icon: "speedometer")
            }
            if snapshot.elapsedMs > 0 {
                hudMetricPill(lf("sel_rw.stream.hud_elapsed_fmt", Double(snapshot.elapsedMs) / 1000.0), icon: "clock")
            }
            if snapshot.glossaryInjectedCount > 0 {
                hudMetricPill(lf("sel_rw.stream.hud_glossary_fmt", Int64(snapshot.glossaryInjectedCount)), icon: "lock.doc")
            }
            if snapshot.isDemo {
                Text(l("sel_rw.badge.demo")).plumeFont(PlumeTypography.keycap)
                    .foregroundStyle(palette.accentSuccess)
                    .padding(.horizontal, 7).padding(.vertical, 2.5)
                    .background(palette.accentSuccessSoft).clipShape(Capsule())
            }
            Spacer()
            if isStreaming {
                Button(action: onStop) {
                    HStack(spacing: 4) {
                        Image(systemName: "stop.fill").font(.system(size: 8.5, weight: .bold))
                        Text(l("sel_rw.stream.stop")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold)
                    }
                    .foregroundStyle(palette.accentDanger)
                    .padding(.horizontal, 9).padding(.vertical, 4)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentDangerSoft))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.accentDanger.opacity(0.32), lineWidth: 1))
                }
                .buttonStyle(PlumePressButtonStyle())
            }
        }
        .padding(.horizontal, 10).padding(.vertical, 7)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private var statusColor: Color {
        isStreaming ? palette.accentAi : (snapshot.wasCanceled ? palette.accentWarning : palette.accentSuccess)
    }

    private var statusLabel: String {
        isStreaming
            ? l("sel_rw.stream.status_live")
            : (snapshot.wasCanceled ? l("sel_rw.stream.status_canceled") : l("sel_rw.stream.status_done"))
    }

    private func hudMetricPill(_ text: String, icon: String) -> some View {
        HStack(spacing: 3.5) {
            Image(systemName: icon).font(.system(size: 9, weight: .semibold)).foregroundStyle(palette.inkTertiary)
            Text(text).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
        }
        .padding(.horizontal, 6).padding(.vertical, 2.5)
        .background(palette.surfaceCard).clipShape(Capsule())
    }

    private var reasoningTraceCard: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 9, leading: 12, bottom: 9, trailing: 12),
            elevation: .flat,
            accentBarColor: palette.accentAi,
            tint: palette.accentAi
        ) {
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 6) {
                    if isReasoningActive && !reduceMotion {
                        ProgressView().controlSize(.mini).scaleEffect(0.72).frame(width: 12, height: 12)
                    } else {
                        Image(systemName: "brain.head.profile").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(palette.accentAi)
                    }
                    Text(isReasoningActive ? l("sel_rw.stream.reasoning_live") : l("sel_rw.stream.reasoning_title"))
                        .plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.accentAi)
                    if hasReasoning {
                        Text(lf("sel_rw.stream.reasoning_chars_fmt", Int64(snapshot.reasoningText.count)))
                            .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                    }
                    Spacer()
                    if hasReasoning {
                        Button {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(snapshot.reasoningText, forType: .string)
                            copiedReasoning = true
                            Task { @MainActor in
                                try? await Task.sleep(for: .milliseconds(1400))
                                copiedReasoning = false
                            }
                        } label: {
                            HStack(spacing: 3) {
                                Image(systemName: copiedReasoning ? "checkmark" : "doc.on.doc").font(.system(size: 9.5, weight: .semibold))
                                Text(copiedReasoning ? l("sel_rw.stream.copied") : l("sel_rw.stream.copy_trace")).plumeFont(PlumeTypography.timestamp)
                            }
                            .foregroundStyle(copiedReasoning ? palette.accentSuccess : palette.inkSecondary)
                        }
                        .buttonStyle(.plain)
                    }
                    Button {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                            isReasoningExpanded.toggle()
                        }
                    } label: {
                        HStack(spacing: 3) {
                            Text(isReasoningExpanded ? l("sel_rw.stream.collapse") : l("sel_rw.stream.expand"))
                                .plumeFont(PlumeTypography.timestamp)
                            Image(systemName: isReasoningExpanded ? "chevron.up" : "chevron.down")
                                .font(.system(size: 9, weight: .semibold))
                        }
                        .foregroundStyle(palette.inkSecondary)
                    }
                    .buttonStyle(.plain)
                }

                if isReasoningExpanded && hasReasoning {
                    ScrollView {
                        Text(snapshot.reasoningText)
                            .font(.system(size: 11.5, weight: .regular, design: .monospaced))
                            .foregroundStyle(palette.inkSecondary)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxHeight: 110)
                }
            }
        }
    }

    private func errorCard(_ err: String) -> some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12),
            elevation: .flat,
            accentBarColor: palette.accentDanger,
            tint: palette.accentDanger
        ) {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 12)).foregroundStyle(palette.accentDanger)
                Text(err).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
                PlumeSubtlePillButton(title: l("sel_rw.stream.retry"), systemImage: "arrow.clockwise", action: onRetry)
            }
        }
    }

    // MARK: - Live Stream & Comparison Diff Cards

    private var liveStreamingCard: some View {
        let livePreview = ComposeSelectionRewriteEngine.liveStreamingRewritePreview(from: snapshot.text)
        return PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 14),
            elevation: .card
        ) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    ProgressView().controlSize(.mini).scaleEffect(0.75)
                    Text(l("sel_rw.stream.streaming_placeholder"))
                        .plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.accentAi)
                    Spacer()
                }
                if !livePreview.isEmpty {
                    Text(livePreview)
                        .plumeFont(PlumeTypography.body).foregroundStyle(palette.inkPrimary)
                        .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    private func completedComparisonCard(_ result: ComposeSelectionRewriteResult) -> some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 12, leading: 13, bottom: 12, trailing: 13),
            elevation: .card,
            accentBarColor: palette.accentSuccess
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                HStack(spacing: 8) {
                    modeSwitcher
                    wordDeltaBadge(result.wordDeltaPercent)
                    if !result.matchedGlossaryTerms.isEmpty {
                        Text(lf("sel_rw.diff.glossary_matched_fmt", result.matchedGlossaryTerms.joined(separator: ", ")))
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.accentPrimary)
                            .lineLimit(1)
                    }
                    Spacer()
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(l("sel_rw.diff.original_label"))
                        .plumeFont(PlumeTypography.sectionHeader)
                        .foregroundStyle(palette.inkTertiary)
                    Text(result.originalText)
                        .plumeFont(PlumeTypography.callout)
                        .foregroundStyle(palette.inkSecondary)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(9)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(l("sel_rw.diff.candidate_label"))
                        .plumeFont(PlumeTypography.sectionHeader)
                        .foregroundStyle(palette.accentSuccess)

                    Group {
                        if displayMode == .diff {
                            Text(buildDiffAttributedString(result.diffTokens))
                                .plumeFont(PlumeTypography.body)
                        } else {
                            Text(result.rewrittenText)
                                .plumeFont(PlumeTypography.body)
                                .foregroundStyle(palette.inkPrimary)
                        }
                    }
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.canvasDetail))
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .strokeBorder(palette.borderSubtle, lineWidth: 1)
                    )
                }
            }
        }
    }

    private var modeSwitcher: some View {
        HStack(spacing: 2) {
            ForEach(CandidateDisplayMode.allCases) { item in
                let active = displayMode == item
                let title = item == .clean ? l("sel_rw.diff.mode_clean") : l("sel_rw.diff.mode_diff")
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        displayMode = item
                    }
                } label: {
                    Text(title)
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(active ? .semibold : .medium)
                        .foregroundStyle(active ? palette.inkPrimary : palette.inkSecondary)
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1)
                                .fill(active ? palette.surfaceCard : Color.clear)
                        )
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
            }
        }
        .padding(2)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func wordDeltaBadge(_ delta: Int) -> some View {
        let label: String
        let fg: Color
        let bg: Color
        if delta == 0 {
            label = l("sel_rw.diff.delta_even")
            fg = palette.inkSecondary
            bg = palette.surfaceSubtle
        } else if delta < 0 {
            label = lf("sel_rw.diff.delta_fmt", "", Int64(delta))
            fg = palette.accentPrimary
            bg = palette.accentPrimarySoft
        } else {
            label = lf("sel_rw.diff.delta_fmt", "+", Int64(delta))
            fg = palette.inkSecondary
            bg = palette.surfaceSubtle
        }
        return Text(label)
            .plumeFont(PlumeTypography.timestamp).fontWeight(.medium)
            .foregroundStyle(fg)
            .padding(.horizontal, 7).padding(.vertical, 3)
            .background(Capsule().fill(bg))
    }

    private func backTranslationAndRationaleCard(_ result: ComposeSelectionRewriteResult) -> some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12),
            elevation: .flat,
            accentBarColor: palette.accentPrimary
        ) {
            VStack(alignment: .leading, spacing: 8) {
                if !result.backTranslation.isEmpty {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 5) {
                            Image(systemName: "arrow.left.arrow.right.circle.fill")
                                .font(.system(size: 11)).foregroundStyle(palette.accentPrimary)
                            Text(l("sel_rw.diff.back_translation_title"))
                                .plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.accentPrimary)
                        }
                        Text(result.backTranslation)
                            .plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkPrimary)
                            .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                    }
                }

                if !result.rationale.isEmpty {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(l("sel_rw.diff.rationale_title"))
                            .plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkTertiary)
                        Text(result.rationale)
                            .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    private func guardIssuesStrip(_ result: ComposeSelectionRewriteResult) -> some View {
        let hasWarnings = result.hasWarnings
        let headerTint = hasWarnings ? palette.accentWarning : palette.accentSuccess
        let headerIcon = hasWarnings ? "exclamationmark.triangle.fill" : "checkmark.shield.fill"
        let headerTitle = hasWarnings
            ? lf("sel_rw.guard.warning_fmt", Int64(result.warningCount))
            : lf("sel_rw.guard.clean_fmt", Int64(result.preservedCount))

        return PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 9, leading: 12, bottom: 9, trailing: 12),
            elevation: .flat,
            accentBarColor: headerTint,
            tint: headerTint
        ) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 5) {
                    Image(systemName: headerIcon).font(.system(size: 11)).foregroundStyle(headerTint)
                    Text(headerTitle).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(headerTint)
                    Spacer()
                }
                PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 5) {
                    ForEach(result.guardIssues) { issue in
                        let isOk = issue.severity == .ok
                        let fg = isOk ? palette.accentSuccess : palette.accentWarning
                        HStack(spacing: 4) {
                            Image(systemName: isOk ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                                .font(.system(size: 9.5))
                            Text(issue.localizedCategoryTitle(localeCode: localeCode))
                                .foregroundStyle(palette.inkSecondary)
                            Text(issue.token)
                                .fontWeight(.semibold)
                        }
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(fg)
                        .padding(.horizontal, 7).padding(.vertical, 3)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1).fill(palette.surfaceCard))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1).strokeBorder(fg.opacity(0.28), lineWidth: 1))
                        .help(issue.detail)
                    }
                }
            }
        }
    }

    private var emptyStateCard: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 26, leading: 18, bottom: 26, trailing: 18),
            elevation: .flat
        ) {
            VStack(spacing: 7) {
                Image(systemName: "text.and.command.macwindow")
                    .font(.system(size: 24, weight: .medium)).foregroundStyle(palette.accentAi.opacity(0.8))
                Text(l("sel_rw.diff.empty_title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                Text(l("sel_rw.diff.empty_subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                    .multilineTextAlignment(.center).frame(maxWidth: 420)
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func buildDiffAttributedString(_ tokens: [ComposeSelectionDiffToken]) -> AttributedString {
        var result = AttributedString()
        for token in tokens {
            var part = AttributedString(token.text)
            switch token.kind {
            case .unchanged:
                part.foregroundColor = palette.inkPrimary
            case .added:
                part.foregroundColor = palette.accentSuccess
                part.backgroundColor = palette.accentSuccessSoft
            case .removed:
                part.foregroundColor = palette.accentDanger
                part.backgroundColor = palette.accentDangerSoft
                part.strikethroughStyle = .single
            }
            result.append(part)
        }
        return result
    }
}
