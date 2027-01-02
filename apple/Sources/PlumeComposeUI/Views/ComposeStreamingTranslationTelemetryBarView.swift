import PlumeAppCore
import PlumeComposeKit
import PlumeModels
import SwiftUI

// MARK: - Live Telemetry Strip

/// Compact Atelier telemetry strip displaying live streaming state, TTFT, elapsed latency,
/// throughput (chars/s), injected glossary rule count, and an instant Stop button.
package struct ComposeStreamingTelemetryRowView: View {
    package let isStreaming: Bool
    package let isReasoningActive: Bool
    package let wasCanceled: Bool
    package let telemetry: ComposeStreamingTelemetry
    package let localeCode: String
    package let onStop: () -> Void

    @Environment(\.plumePalette) private var palette

    package init(
        isStreaming: Bool,
        isReasoningActive: Bool,
        wasCanceled: Bool,
        telemetry: ComposeStreamingTelemetry,
        localeCode: String,
        onStop: @escaping () -> Void
    ) {
        self.isStreaming = isStreaming
        self.isReasoningActive = isReasoningActive
        self.wasCanceled = wasCanceled
        self.telemetry = telemetry
        self.localeCode = localeCode
        self.onStop = onStop
    }

    package var body: some View {
        HStack(spacing: 6) {
            if isStreaming {
                HStack(spacing: 5) {
                    ProgressView()
                        .controlSize(.mini)
                    Text(ComposeStreamingTranslationL10n.string(
                        isReasoningActive
                            ? "compose.stream_tr.status.thinking"
                            : "compose.stream_tr.status.streaming",
                        localeCode: localeCode
                    ))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(isReasoningActive ? palette.accentAi : palette.accentPrimary)
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 2.5)
                .background(
                    Capsule()
                        .fill(isReasoningActive ? palette.accentAiSoft : palette.accentPrimarySoft)
                )
            } else if wasCanceled {
                Label(
                    ComposeStreamingTranslationL10n.string("compose.stream_tr.status.stopped", localeCode: localeCode),
                    systemImage: "stop.circle.fill"
                )
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.medium)
                .foregroundStyle(palette.accentWarning)
                .padding(.horizontal, 7)
                .padding(.vertical, 2.5)
                .background(Capsule().fill(palette.accentWarningSoft))
            }

            if let ttft = telemetry.ttftMs {
                metricPill(
                    ComposeStreamingTranslationL10n.format(
                        "compose.stream_tr.telemetry.ttft",
                        localeCode: localeCode,
                        Int64(ttft)
                    )
                )
            }

            if telemetry.elapsedMs > 0 {
                let elapsedLabel: String = {
                    if telemetry.elapsedMs < 1000 {
                        return ComposeStreamingTranslationL10n.format(
                            "compose.stream_tr.telemetry.elapsed_ms",
                            localeCode: localeCode,
                            Int64(telemetry.elapsedMs)
                        )
                    } else {
                        return ComposeStreamingTranslationL10n.format(
                            "compose.stream_tr.telemetry.elapsed_s",
                            localeCode: localeCode,
                            Double(telemetry.elapsedMs) / 1000.0
                        )
                    }
                }()
                metricPill(elapsedLabel)
            }

            if telemetry.charsPerSecond >= 1 {
                metricPill(
                    ComposeStreamingTranslationL10n.format(
                        "compose.stream_tr.telemetry.speed",
                        localeCode: localeCode,
                        Int64(telemetry.charsPerSecond.rounded())
                    )
                )
            }

            if telemetry.glossaryInjectedCount > 0 {
                Label(
                    ComposeStreamingTranslationL10n.format(
                        "compose.stream_tr.telemetry.glossary",
                        localeCode: localeCode,
                        Int64(telemetry.glossaryInjectedCount)
                    ),
                    systemImage: "text.book.closed.fill"
                )
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.accentAi)
                .padding(.horizontal, 6.5)
                .padding(.vertical, 2)
                .background(Capsule().fill(palette.accentAiSoft))
            }

            Spacer(minLength: 4)

            if isStreaming {
                Button {
                    onStop()
                } label: {
                    HStack(spacing: 3.5) {
                        Image(systemName: "stop.fill")
                            .font(.system(size: 8.5, weight: .bold))
                        Text(ComposeStreamingTranslationL10n.string("compose.stream_tr.stop", localeCode: localeCode))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.semibold)
                    }
                    .foregroundStyle(palette.accentDanger)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(palette.accentDangerSoft))
                    .overlay(
                        Capsule()
                            .strokeBorder(palette.accentDanger.opacity(0.32), lineWidth: 1)
                    )
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                .help(ComposeStreamingTranslationL10n.string("compose.stream_tr.stop.help", localeCode: localeCode))
            }
        }
    }

    private func metricPill(_ text: String) -> some View {
        Text(text)
            .plumeFont(PlumeTypography.timestamp)
            .monospacedDigit()
            .foregroundStyle(palette.inkSecondary)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule().fill(palette.surfaceSubtle))
            .overlay(
                Capsule()
                    .strokeBorder(palette.borderSubtle, lineWidth: 0.8)
            )
    }
}

// MARK: - Collapsible Responses API Reasoning Trace

/// Collapsible disclosure surfacing Responses API `complete_text_reasoning` notes on cultural
/// register, honorifics, and terminology choices.
package struct ComposeStreamingReasoningDisclosureView: View {
    package let titleKey: String
    package let reasoningText: String
    package let isActive: Bool
    package let localeCode: String

    @State private var isExpanded: Bool = false
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    package init(
        titleKey: String,
        reasoningText: String,
        isActive: Bool,
        localeCode: String
    ) {
        self.titleKey = titleKey
        self.reasoningText = reasoningText
        self.isActive = isActive
        self.localeCode = localeCode
    }

    package var body: some View {
        let trimmed = reasoningText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty || isActive {
            VStack(alignment: .leading, spacing: 5) {
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        isExpanded.toggle()
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                            .font(.system(size: 8.5, weight: .semibold))
                            .foregroundStyle(palette.inkTertiary)
                            .frame(width: 10)
                        Image(systemName: "brain.head.profile")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(palette.accentAi)
                        Text(ComposeStreamingTranslationL10n.string(titleKey, localeCode: localeCode))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.medium)
                            .foregroundStyle(palette.inkSecondary)

                        if isActive {
                            Text(ComposeStreamingTranslationL10n.string("compose.stream_tr.reasoning.active", localeCode: localeCode))
                                .plumeFont(PlumeTypography.timestamp)
                                .foregroundStyle(palette.accentAi)
                        } else if !trimmed.isEmpty {
                            Text("·")
                                .foregroundStyle(palette.inkTertiary)
                            Text(ComposeStreamingTranslationL10n.format(
                                "compose.stream_tr.reasoning.chars",
                                localeCode: localeCode,
                                Int64(trimmed.count)
                            ))
                            .plumeFont(PlumeTypography.timestamp)
                            .monospacedDigit()
                            .foregroundStyle(palette.inkTertiary)
                        }
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if isExpanded && !trimmed.isEmpty {
                    ScrollView {
                        Text(trimmed)
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkSecondary)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(minHeight: 48, maxHeight: 82)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(palette.canvasDetail.opacity(palette.isDark ? 0.55 : 0.72))
                    )
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .strokeBorder(palette.accentAi.opacity(0.18), lineWidth: 0.9)
                    )
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(palette.surfaceSubtle.opacity(0.85))
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .strokeBorder(palette.borderSubtle, lineWidth: 0.8)
            )
        }
    }
}

// MARK: - SQLite Glossary Compliance Strip & Quick-Save Popover

/// Renders color-coded glossary compliance pills (**Locked OK** vs **Drifted**), one-click
/// **Re-enforce Glossary** re-translation, and an inline **+ Save Term** quick-add popover.
package struct ComposeGlossaryComplianceStripView: View {
    package let items: [ComposeGlossaryComplianceItem]
    package let isStreaming: Bool
    package let saveFeedback: String?
    package let localeCode: String
    package let onReenforceGlossary: () -> Void
    package let onSaveGlossaryTerm: (String, String) -> Void

    @State private var showSavePopover: Bool = false
    @State private var draftSourceTerm: String = ""
    @State private var draftTargetTerm: String = ""
    @State private var draftKeepOriginal: Bool = false
    @Environment(\.plumePalette) private var palette

    package init(
        items: [ComposeGlossaryComplianceItem],
        isStreaming: Bool,
        saveFeedback: String?,
        localeCode: String,
        onReenforceGlossary: @escaping () -> Void,
        onSaveGlossaryTerm: @escaping (String, String) -> Void
    ) {
        self.items = items
        self.isStreaming = isStreaming
        self.saveFeedback = saveFeedback
        self.localeCode = localeCode
        self.onReenforceGlossary = onReenforceGlossary
        self.onSaveGlossaryTerm = onSaveGlossaryTerm
    }

    private var hasDrifted: Bool {
        items.contains { $0.status == .drifted }
    }

    package var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Image(systemName: "text.book.closed.fill")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(hasDrifted ? palette.accentWarning : palette.accentAi)

                Text(ComposeStreamingTranslationL10n.string("compose.stream_tr.glossary.section", localeCode: localeCode))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)

                if !items.isEmpty {
                    let honored = items.filter { $0.status != .drifted }.count
                    let drifted = items.count - honored
                    if honored > 0 {
                        Text(ComposeStreamingTranslationL10n.format(
                            "compose.stream_tr.glossary.honored_count",
                            localeCode: localeCode,
                            Int64(honored)
                        ))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.accentSuccess)
                    }
                    if drifted > 0 {
                        Text(ComposeStreamingTranslationL10n.format(
                            "compose.stream_tr.glossary.drifted_count",
                            localeCode: localeCode,
                            Int64(drifted)
                        ))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.accentWarning)
                    }
                } else {
                    Text(ComposeStreamingTranslationL10n.string("compose.stream_tr.glossary.no_matches_hint", localeCode: localeCode))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                if let feedback = saveFeedback, !feedback.isEmpty {
                    Label(feedback, systemImage: "checkmark.circle.fill")
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.accentSuccess)
                        .lineLimit(1)
                }

                if hasDrifted && !isStreaming {
                    Button {
                        onReenforceGlossary()
                    } label: {
                        HStack(spacing: 3.5) {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 9.5, weight: .semibold))
                            Text(ComposeStreamingTranslationL10n.string("compose.stream_tr.glossary.reenforce", localeCode: localeCode))
                                .plumeFont(PlumeTypography.timestamp)
                                .fontWeight(.semibold)
                        }
                        .foregroundStyle(palette.accentWarning)
                        .padding(.horizontal, 7.5)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(palette.accentWarningSoft))
                        .overlay(
                            Capsule()
                                .strokeBorder(palette.accentWarning.opacity(0.32), lineWidth: 1)
                        )
                    }
                    .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                    .help(ComposeStreamingTranslationL10n.string("compose.stream_tr.glossary.reenforce.help", localeCode: localeCode))
                }

                Button {
                    showSavePopover = true
                } label: {
                    HStack(spacing: 3.5) {
                        Image(systemName: "plus.circle.fill")
                            .font(.system(size: 9.5, weight: .semibold))
                        Text(ComposeStreamingTranslationL10n.string("compose.stream_tr.glossary.save_cta", localeCode: localeCode))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.medium)
                    }
                    .foregroundStyle(palette.accentAi)
                    .padding(.horizontal, 7.5)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(palette.accentAiSoft))
                    .overlay(
                        Capsule()
                            .strokeBorder(palette.accentAi.opacity(0.28), lineWidth: 1)
                    )
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                .help(ComposeStreamingTranslationL10n.string("compose.stream_tr.glossary.save_cta.help", localeCode: localeCode))
                .popover(isPresented: $showSavePopover, arrowEdge: .bottom) {
                    saveTermPopoverContent
                }
            }

            if !items.isEmpty {
                PlumeFlowLayout(horizontalSpacing: 5, verticalSpacing: 5) {
                    ForEach(items) { item in
                        compliancePill(item)
                    }
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5.5)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .fill(palette.surfaceSubtle)
        )
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .strokeBorder(
                    hasDrifted ? palette.accentWarning.opacity(0.32) : palette.borderSubtle,
                    lineWidth: 0.9
                )
        )
    }

    private func compliancePill(_ item: ComposeGlossaryComplianceItem) -> some View {
        let icon: String
        let fg: Color
        let bg: Color
        let label: String

        switch item.status {
        case .honored:
            icon = "checkmark.seal.fill"
            fg = palette.accentSuccess
            bg = palette.accentSuccessSoft
            label = "\(item.sourceTerm) → \(item.expectedTarget)"
        case .lockedUntranslated:
            icon = "lock.fill"
            fg = palette.accentPrimary
            bg = palette.accentPrimarySoft
            label = "\(item.sourceTerm) · \(ComposeStreamingTranslationL10n.string("compose.stream_tr.glossary.locked_tag", localeCode: localeCode))"
        case .drifted:
            icon = "exclamationmark.triangle.fill"
            fg = palette.accentWarning
            bg = palette.accentWarningSoft
            label = item.sourceTerm == item.expectedTarget
                ? item.sourceTerm
                : "\(item.sourceTerm) ≠ \(item.expectedTarget)"
        }

        return HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 9.5, weight: .semibold))
            Text(label)
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.medium)
                .lineLimit(1)
        }
        .foregroundStyle(fg)
        .padding(.horizontal, 7)
        .padding(.vertical, 2.5)
        .background(Capsule().fill(bg))
    }

    private var saveTermPopoverContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(ComposeStreamingTranslationL10n.string("compose.stream_tr.glossary.popover.title", localeCode: localeCode))
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkPrimary)

            TextField(
                ComposeStreamingTranslationL10n.string("compose.stream_tr.glossary.popover.source", localeCode: localeCode),
                text: $draftSourceTerm
            )
            .textFieldStyle(.roundedBorder)

            Toggle(
                ComposeStreamingTranslationL10n.string("compose.stream_tr.glossary.popover.keep_original", localeCode: localeCode),
                isOn: $draftKeepOriginal
            )
            .toggleStyle(.checkbox)
            .plumeFont(PlumeTypography.timestamp)

            if !draftKeepOriginal {
                TextField(
                    ComposeStreamingTranslationL10n.string("compose.stream_tr.glossary.popover.target", localeCode: localeCode),
                    text: $draftTargetTerm
                )
                .textFieldStyle(.roundedBorder)
            }

            HStack {
                Spacer()
                Button {
                    let src = draftSourceTerm.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !src.isEmpty else { return }
                    let tgt = draftKeepOriginal ? "" : draftTargetTerm.trimmingCharacters(in: .whitespacesAndNewlines)
                    onSaveGlossaryTerm(src, tgt)
                    draftSourceTerm = ""
                    draftTargetTerm = ""
                    draftKeepOriginal = false
                    showSavePopover = false
                } label: {
                    Text(ComposeStreamingTranslationL10n.string("compose.stream_tr.glossary.popover.submit", localeCode: localeCode))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkOnAccent)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                .fill(palette.accentPrimary)
                        )
                }
                .buttonStyle(PlumePressButtonStyle())
                .disabled(draftSourceTerm.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(12)
        .frame(width: 280)
    }
}

// MARK: - Back-Translation Fidelity Verdict Pill

package struct ComposeBackTranslationVerdictPillView: View {
    package let verdict: ComposeBackTranslationVerdict
    package let localeCode: String

    @Environment(\.plumePalette) private var palette

    package init(verdict: ComposeBackTranslationVerdict, localeCode: String) {
        self.verdict = verdict
        self.localeCode = localeCode
    }

    package var body: some View {
        let icon: String
        let fg: Color
        let bg: Color
        let titleKey: String
        let helpKey: String

        switch verdict {
        case .exact:
            icon = "checkmark.shield.fill"
            fg = palette.accentSuccess
            bg = palette.accentSuccessSoft
            titleKey = "compose.stream_tr.verdict.exact"
            helpKey = "compose.stream_tr.verdict.exact.help"
        case .minorNuance:
            icon = "sparkles"
            fg = palette.accentWarning
            bg = palette.accentWarningSoft
            titleKey = "compose.stream_tr.verdict.minor_nuance"
            helpKey = "compose.stream_tr.verdict.minor_nuance.help"
        case .riskyDrift:
            icon = "exclamationmark.octagon.fill"
            fg = palette.accentDanger
            bg = palette.accentDangerSoft
            titleKey = "compose.stream_tr.verdict.risky_drift"
            helpKey = "compose.stream_tr.verdict.risky_drift.help"
        }

        return Label(
            ComposeStreamingTranslationL10n.string(titleKey, localeCode: localeCode),
            systemImage: icon
        )
        .plumeFont(PlumeTypography.timestamp)
        .fontWeight(.semibold)
        .foregroundStyle(fg)
        .padding(.horizontal, 7)
        .padding(.vertical, 2)
        .background(Capsule().fill(bg))
        .help(ComposeStreamingTranslationL10n.string(helpKey, localeCode: localeCode))
    }
}

// MARK: - Live Streaming Forward & Back-Translation Containers

package struct ComposeStreamingForwardLiveView: View {
    package let snapshot: ComposeStreamingSessionSnapshot
    package let localeCode: String
    package let onStop: () -> Void

    @Environment(\.plumePalette) private var palette

    package init(
        snapshot: ComposeStreamingSessionSnapshot,
        localeCode: String,
        onStop: @escaping () -> Void
    ) {
        self.snapshot = snapshot
        self.localeCode = localeCode
        self.onStop = onStop
    }

    package var body: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            ComposeStreamingTelemetryRowView(
                isStreaming: true,
                isReasoningActive: snapshot.isReasoningActive,
                wasCanceled: false,
                telemetry: snapshot.telemetry,
                localeCode: localeCode,
                onStop: onStop
            )

            ComposeStreamingReasoningDisclosureView(
                titleKey: "compose.stream_tr.reasoning.forward_title",
                reasoningText: snapshot.forwardReasoning,
                isActive: snapshot.isReasoningActive,
                localeCode: localeCode
            )

            if let liveSubject = snapshot.liveTranslatedSubject,
               !liveSubject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(ComposeCrossLangL10n.format(
                    "compose.crosslang.subject_prefix",
                    localeCode: localeCode,
                    liveSubject
                ))
                .plumeFont(PlumeTypography.rowSubjectUnread)
                .foregroundStyle(palette.inkPrimary)
                .textSelection(.enabled)
                .lineLimit(2)
            }

            ScrollView {
                let trimmed = snapshot.liveTranslatedBody.trimmingCharacters(in: .whitespacesAndNewlines)
                if trimmed.isEmpty {
                    Text(ComposeStreamingTranslationL10n.string("compose.stream_tr.awaiting_tokens", localeCode: localeCode))
                        .plumeFont(PlumeTypography.callout)
                        .foregroundStyle(palette.inkTertiary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Text(snapshot.liveTranslatedBody)
                        .plumeFont(PlumeTypography.callout)
                        .foregroundStyle(palette.inkPrimary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(minHeight: 56, maxHeight: 118)
            .padding(PlumeMetrics.space2 + 2)
            .background(palette.canvasDetail.opacity(palette.isDark ? 0.72 : 0.90))
            .clipShape(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm))
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .strokeBorder(palette.accentPrimary.opacity(0.28), lineWidth: 1)
            )
        }
    }
}

package struct ComposeStreamingBackTranslationLiveView: View {
    package let snapshot: ComposeStreamingSessionSnapshot
    package let backTargetLanguage: TranslationTargetLanguage
    package let localeCode: String
    package let onStop: () -> Void

    @Environment(\.plumePalette) private var palette

    package init(
        snapshot: ComposeStreamingSessionSnapshot,
        backTargetLanguage: TranslationTargetLanguage,
        localeCode: String,
        onStop: @escaping () -> Void
    ) {
        self.snapshot = snapshot
        self.backTargetLanguage = backTargetLanguage
        self.localeCode = localeCode
        self.onStop = onStop
    }

    package var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                ProgressView()
                    .controlSize(.mini)
                Text("\(ComposeStreamingTranslationL10n.string("compose.stream_tr.status.back_streaming", localeCode: localeCode)) (\(backTargetLanguage.nativeName))")
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                Spacer()
                Button {
                    onStop()
                } label: {
                    HStack(spacing: 3.5) {
                        Image(systemName: "stop.fill")
                            .font(.system(size: 8.5, weight: .bold))
                        Text(ComposeStreamingTranslationL10n.string("compose.stream_tr.stop", localeCode: localeCode))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.semibold)
                    }
                    .foregroundStyle(palette.accentDanger)
                    .padding(.horizontal, 7.5)
                    .padding(.vertical, 2.5)
                    .background(Capsule().fill(palette.accentDangerSoft))
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
            }

            ComposeStreamingReasoningDisclosureView(
                titleKey: "compose.stream_tr.reasoning.back_title",
                reasoningText: snapshot.backReasoning,
                isActive: snapshot.isReasoningActive,
                localeCode: localeCode
            )

            if let liveBackSubj = snapshot.liveBackTranslatedSubject,
               !liveBackSubj.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(ComposeCrossLangL10n.format(
                    "compose.crosslang.subject_prefix",
                    localeCode: localeCode,
                    liveBackSubj
                ))
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(2)
            }

            if !snapshot.liveBackTranslatedBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                ScrollView {
                    Text(snapshot.liveBackTranslatedBody)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(minHeight: 48, maxHeight: 92)
            }
        }
        .padding(PlumeMetrics.space2 + 1)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .fill(palette.surfaceSubtle)
        )
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .strokeBorder(palette.accentAi.opacity(0.28), lineWidth: 1)
        )
    }
}
