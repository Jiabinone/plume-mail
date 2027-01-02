import AppKit
import PlumeAppCore
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// Collapsible Atelier telemetry & reasoning disclosure bar mounted beneath the Reader's
/// translation header stack. Surfaces live Responses API reasoning traces (`translate_reasoning`),
/// TTFT / elapsed latency metrics, and deterministic Terminology Glossary hit/drift audits with
/// 1-click force re-translation.
@MainActor
package struct TranslationStreamReasoningBarView: View {
    package let store: AppStore
    package let detail: MessageDetail
    package let translation: EmailTranslationResult?
    package let onForceGlossaryRetranslate: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var isExpanded: Bool = false
    @State private var userToggledManually: Bool = false
    @State private var isPulsing: Bool = false
    @State private var isCopied: Bool = false
    @State private var copyResetTask: Task<Void, Never>? = nil

    package init(
        store: AppStore,
        detail: MessageDetail,
        translation: EmailTranslationResult?,
        onForceGlossaryRetranslate: @escaping () -> Void
    ) {
        self.store = store
        self.detail = detail
        self.translation = translation
        self.onForceGlossaryRetranslate = onForceGlossaryRetranslate
    }

    private var localeCode: String {
        store.effectiveLocaleCode
    }

    private var telemetry: TranslationMessageStreamTelemetry? {
        TranslationStreamReasoningHub.shared.state(for: detail.summary.id)
    }

    private var audit: TranslationGlossaryFidelityAudit {
        TranslationStreamFidelityEngine.audit(
            detail: detail,
            translation: translation,
            glossaryEntries: TranslationGlossaryStore.shared.entries
        )
    }

    private func s(_ key: String) -> String {
        TranslationStreamFidelityL10n.string(key, localeCode: localeCode)
    }

    package var body: some View {
        let currentTelemetry = telemetry
        let currentAudit = audit
        let isReasoningActive = currentTelemetry?.isReasoningActive ?? false
        let hasReasoning = currentTelemetry?.hasReasoning ?? false
        let hasGlossaryMatches = currentAudit.matchedCount > 0

        if hasReasoning || hasGlossaryMatches || isReasoningActive {
            let trimmedTrace = currentTelemetry?.reasoningText
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let isStreaming = store.isStreamingTranslation
            let hasDrift = currentAudit.driftedCount > 0 && !isStreaming
            let accentColor = resolveAccentColor(
                isReasoningActive: isReasoningActive,
                hasDrift: hasDrift,
                allVerified: currentAudit.allVerified
            )
            let cardTint: Color? = (isReasoningActive || hasDrift) ? accentColor : nil

            PlumeGlassCard(
                cornerRadius: PlumeMetrics.radiusMd,
                padding: EdgeInsets(top: 7, leading: 12, bottom: 7, trailing: 10),
                elevation: .flat,
                accentBarColor: accentColor,
                tint: cardTint,
                borderColor: isReasoningActive
                    ? palette.accentAi.opacity(palette.isDark ? 0.42 : 0.28)
                    : nil
            ) {
                VStack(alignment: .leading, spacing: 0) {
                    summaryHeaderRow(
                        telemetry: currentTelemetry,
                        audit: currentAudit,
                        isReasoningActive: isReasoningActive,
                        hasReasoning: hasReasoning,
                        isStreaming: isStreaming,
                        hasDrift: hasDrift
                    )

                    if isExpanded {
                        Rectangle()
                            .fill(palette.borderSubtle)
                            .frame(height: 1)
                            .padding(.vertical, 6)

                        expandedDrawerBody(
                            trimmedTrace: trimmedTrace,
                            isReasoningActive: isReasoningActive,
                            hasReasoning: hasReasoning,
                            audit: currentAudit,
                            isStreaming: isStreaming
                        )
                        .transition(
                            PlumeMotion.scaleRevealTransition(
                                anchor: .top,
                                reduceMotion: reduceMotion
                            )
                        )
                    }
                }
            }
            .onAppear {
                if isReasoningActive {
                    isExpanded = true
                }
                updatePulseState(isActive: isReasoningActive)
            }
            .onChange(of: detail.summary.id) { _, _ in
                userToggledManually = false
                isCopied = false
                let nextActive = telemetry?.isReasoningActive ?? false
                isExpanded = nextActive
                updatePulseState(isActive: nextActive)
            }
            .onChange(of: isReasoningActive) { wasActive, nowActive in
                if !wasActive && nowActive {
                    userToggledManually = false
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        isExpanded = true
                    }
                    updatePulseState(isActive: true)
                } else if wasActive && !nowActive {
                    updatePulseState(isActive: false)
                    if !userToggledManually {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                            isExpanded = false
                        }
                    }
                }
            }
            .onDisappear {
                copyResetTask?.cancel()
                copyResetTask = nil
            }
        }
    }

    // MARK: - Top Summary Row

    private func summaryHeaderRow(
        telemetry: TranslationMessageStreamTelemetry?,
        audit: TranslationGlossaryFidelityAudit,
        isReasoningActive: Bool,
        hasReasoning: Bool,
        isStreaming: Bool,
        hasDrift: Bool
    ) -> some View {
        HStack(alignment: .center, spacing: 8) {
            Button {
                userToggledManually = true
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    isExpanded.toggle()
                }
            } label: {
                HStack(alignment: .center, spacing: 6) {
                    Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                        .font(.system(size: 8.5, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)
                        .frame(width: 9)

                    PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 4) {
                        if isReasoningActive || hasReasoning {
                            reasoningSummaryPill(
                                telemetry: telemetry,
                                isReasoningActive: isReasoningActive
                            )
                        }

                        if let ttftMs = telemetry?.ttftMs, ttftMs > 0 {
                            ttftPill(
                                ttftMs: ttftMs,
                                totalElapsedMs: telemetry?.totalElapsedMs ?? 0
                            )
                        }

                        if audit.matchedCount > 0 {
                            glossaryFidelityPill(audit: audit, isStreaming: isStreaming)
                        }
                    }

                    Spacer(minLength: 4)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()

            if hasDrift {
                Button {
                    onForceGlossaryRetranslate()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .font(.system(size: 9.5, weight: .semibold))
                        Text(s("action.force_retranslate_compact"))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.semibold)
                    }
                    .foregroundStyle(palette.accentWarning)
                    .padding(.horizontal, 7.5)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(palette.accentWarningSoft))
                    .overlay(
                        Capsule().strokeBorder(
                            palette.accentWarning.opacity(palette.isDark ? 0.40 : 0.30),
                            lineWidth: 1
                        )
                    )
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                .focusEffectDisabled()
                .help(s("action.force_retranslate_help"))
                .accessibilityLabel(s("action.force_retranslate"))
            }

            Button {
                userToggledManually = true
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    isExpanded.toggle()
                }
            } label: {
                Text(s(isExpanded ? "action.collapse" : "action.expand"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()
        }
    }

    @ViewBuilder
    private func reasoningSummaryPill(
        telemetry: TranslationMessageStreamTelemetry?,
        isReasoningActive: Bool
    ) -> some View {
        if isReasoningActive, let telemetry {
            TimelineView(.periodic(from: .now, by: 0.25)) { context in
                let elapsedStr = TranslationStreamFidelityEngine.formatDurationMs(
                    telemetry.liveReasoningElapsedMs(now: context.date)
                )
                let label = TranslationStreamFidelityL10n.format(
                    "reasoning.live_with_duration",
                    localeCode: localeCode,
                    elapsedStr
                )
                HStack(spacing: 5) {
                    if !reduceMotion {
                        Circle()
                            .fill(palette.accentAi)
                            .frame(width: 6, height: 6)
                            .opacity(isPulsing ? 0.30 : 1.0)
                    } else {
                        Image(systemName: "sparkles")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(palette.accentAi)
                    }
                    Text(label)
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .monospacedDigit()
                        .foregroundStyle(palette.accentAi)
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(Capsule().fill(palette.accentAiSoft))
                .overlay(
                    Capsule().strokeBorder(palette.accentAi.opacity(0.28), lineWidth: 1)
                )
                .fixedSize()
            }
        } else {
            let elapsedMs = telemetry?.reasoningElapsedMs ?? 0
            let label: String = elapsedMs > 0
                ? TranslationStreamFidelityL10n.format(
                    "reasoning.thought_for",
                    localeCode: localeCode,
                    TranslationStreamFidelityEngine.formatDurationMs(elapsedMs)
                )
                : s("reasoning.completed_title")

            HStack(spacing: 4.5) {
                Image(systemName: "sparkles")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
                Text(label)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .monospacedDigit()
                    .foregroundStyle(palette.inkSecondary)
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Capsule().fill(palette.surfaceSubtle))
            .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1))
            .fixedSize()
        }
    }

    private func ttftPill(ttftMs: Int, totalElapsedMs: Int) -> some View {
        let ttftText = TranslationStreamFidelityL10n.format(
            "reasoning.ttft",
            localeCode: localeCode,
            TranslationStreamFidelityEngine.formatDurationMs(ttftMs)
        )
        let helpText: String = totalElapsedMs > 0
            ? "\(ttftText) · \(TranslationStreamFidelityL10n.format("reasoning.total_elapsed", localeCode: localeCode, TranslationStreamFidelityEngine.formatDurationMs(totalElapsedMs)))"
            : ttftText

        return Text(ttftText)
            .plumeFont(PlumeTypography.timestamp)
            .monospacedDigit()
            .foregroundStyle(palette.inkTertiary)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule().fill(palette.surfaceCard))
            .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1))
            .fixedSize()
            .help(helpText)
    }

    private func glossaryFidelityPill(
        audit: TranslationGlossaryFidelityAudit,
        isStreaming: Bool
    ) -> some View {
        let isDrift = audit.driftedCount > 0 && !isStreaming
        let fgColor: Color = audit.allVerified
            ? palette.accentSuccess
            : (isDrift ? palette.accentWarning : palette.inkSecondary)
        let bgColor: Color = audit.allVerified
            ? palette.accentSuccessSoft
            : (isDrift ? palette.accentWarningSoft : palette.surfaceSubtle)
        let iconName = audit.allVerified
            ? "checkmark.seal.fill"
            : (isDrift ? "exclamationmark.triangle.fill" : "character.book.closed")
        let badgeText = audit.driftedCount > 0
            ? TranslationStreamFidelityL10n.format(
                "glossary.drift_badge",
                localeCode: localeCode,
                audit.verifiedCount,
                audit.matchedCount,
                audit.driftedCount
            )
            : TranslationStreamFidelityL10n.format(
                "glossary.verified_badge",
                localeCode: localeCode,
                audit.verifiedCount,
                audit.matchedCount
            )

        return HStack(spacing: 4) {
            Image(systemName: iconName)
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(fgColor)
            Text(badgeText)
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .monospacedDigit()
                .foregroundStyle(fgColor)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 2)
        .background(Capsule().fill(bgColor))
        .overlay(
            Capsule().strokeBorder(
                (audit.allVerified || isDrift)
                    ? fgColor.opacity(palette.isDark ? 0.34 : 0.24)
                    : palette.borderSubtle,
                lineWidth: 1
            )
        )
        .fixedSize()
    }

    // MARK: - Expandable Detail Drawer

    private func expandedDrawerBody(
        trimmedTrace: String,
        isReasoningActive: Bool,
        hasReasoning: Bool,
        audit: TranslationGlossaryFidelityAudit,
        isStreaming: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
            if hasReasoning || isReasoningActive {
                reasoningTraceSection(
                    trimmedTrace: trimmedTrace,
                    isReasoningActive: isReasoningActive
                )
            }

            if audit.matchedCount > 0 {
                glossaryAuditSection(audit: audit, isStreaming: isStreaming)
            }
        }
        .padding(.bottom, 2)
    }

    private func reasoningTraceSection(
        trimmedTrace: String,
        isReasoningActive: Bool
    ) -> some View {
        let stepCount = countSteps(in: trimmedTrace)
        let metricsLabel: String? = {
            guard !trimmedTrace.isEmpty else { return nil }
            if stepCount > 1 {
                return TranslationStreamFidelityL10n.format(
                    "reasoning.steps_chars",
                    localeCode: localeCode,
                    stepCount,
                    trimmedTrace.count
                )
            }
            return TranslationStreamFidelityL10n.format(
                "reasoning.chars",
                localeCode: localeCode,
                trimmedTrace.count
            )
        }()

        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Image(systemName: "brain.head.profile")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
                Text(s("reasoning.section_title"))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkSecondary)

                if let metricsLabel {
                    Text(metricsLabel)
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                }

                Spacer(minLength: 4)

                if !trimmedTrace.isEmpty {
                    Button {
                        copyTrace(trimmedTrace)
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: isCopied ? "checkmark" : "doc.on.doc")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(isCopied ? palette.accentSuccess : palette.inkSecondary)
                            Text(s(isCopied ? "action.copied" : "action.copy"))
                                .plumeFont(PlumeTypography.timestamp)
                                .fontWeight(.medium)
                                .foregroundStyle(isCopied ? palette.accentSuccess : palette.inkSecondary)
                        }
                        .padding(.horizontal, 6.5)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(palette.surfaceCard))
                        .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1))
                    }
                    .buttonStyle(PlumePressButtonStyle())
                    .focusEffectDisabled()
                    .help(s("action.copy_help"))
                }
            }

            HStack(alignment: .top, spacing: PlumeMetrics.space2) {
                RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                    .fill(palette.accentAi.opacity(palette.isDark ? 0.52 : 0.36))
                    .frame(width: 2.5)

                if trimmedTrace.isEmpty {
                    HStack(spacing: 6) {
                        if isReasoningActive && !reduceMotion {
                            ProgressView()
                                .controlSize(.mini)
                                .scaleEffect(0.72)
                        }
                        Text(s("reasoning.waiting"))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkTertiary)
                    }
                    .padding(.vertical, 2)
                } else if trimmedTrace.count > 360 {
                    ScrollView {
                        traceTextView(trimmedTrace)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxHeight: 130)
                } else {
                    traceTextView(trimmedTrace)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.vertical, 2)
        }
    }

    private func traceTextView(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11.5, weight: .regular, design: .monospaced))
            .lineSpacing(3)
            .foregroundStyle(palette.inkSecondary)
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func glossaryAuditSection(
        audit: TranslationGlossaryFidelityAudit,
        isStreaming: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "character.book.closed")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(audit.allVerified ? palette.accentSuccess : palette.accentWarning)
                Text(s("glossary.section_title"))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkSecondary)
                Spacer(minLength: 4)
            }

            PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                ForEach(audit.entries) { entry in
                    glossaryTermChip(entry)
                }
            }

            if audit.driftedCount > 0 && !isStreaming {
                HStack(spacing: 8) {
                    Text(s("glossary.drift_hint"))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 4)
                    PlumeSubtlePillButton(
                        title: s("action.force_retranslate"),
                        systemImage: "arrow.triangle.2.circlepath",
                        prominentTint: palette.accentWarning,
                        horizontalPadding: 9
                    ) {
                        onForceGlossaryRetranslate()
                    }
                }
                .padding(.top, 2)
            }
        }
    }

    private func glossaryTermChip(_ entry: GlossaryTermAuditEntry) -> some View {
        let isVerified = entry.status == .verified
        let fgColor = isVerified ? palette.accentSuccess : palette.accentWarning
        let bgColor = isVerified ? palette.accentSuccessSoft : palette.accentWarningSoft
        let iconName = isVerified ? "checkmark.circle.fill" : "exclamationmark.triangle.fill"
        let chipText: String = entry.preserveOriginal
            ? TranslationStreamFidelityL10n.format(
                "glossary.term_keep",
                localeCode: localeCode,
                entry.source
            )
            : TranslationStreamFidelityL10n.format(
                "glossary.term_map",
                localeCode: localeCode,
                entry.source,
                entry.expectedDisplay
            )
        let statusLine = s(isVerified ? "glossary.status.verified" : "glossary.status.drifted")
        let tooltip = entry.note.isEmpty ? statusLine : "\(statusLine) · \(entry.note)"

        return HStack(spacing: 4) {
            Image(systemName: iconName)
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(fgColor)
            Text(chipText)
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.medium)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)
        }
        .padding(.horizontal, 7.5)
        .padding(.vertical, 3)
        .background(Capsule().fill(bgColor))
        .overlay(
            Capsule().strokeBorder(
                fgColor.opacity(palette.isDark ? 0.34 : 0.24),
                lineWidth: 1
            )
        )
        .fixedSize()
        .help(tooltip)
    }

    // MARK: - Helpers

    private func resolveAccentColor(
        isReasoningActive: Bool,
        hasDrift: Bool,
        allVerified: Bool
    ) -> Color {
        if isReasoningActive {
            return palette.accentAi
        }
        if hasDrift {
            return palette.accentWarning
        }
        if allVerified {
            return palette.accentSuccess
        }
        return palette.accentAi
    }

    private func updatePulseState(isActive: Bool) {
        guard isActive && !reduceMotion else {
            isPulsing = false
            return
        }
        withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) {
            isPulsing = true
        }
    }

    private func countSteps(in text: String) -> Int {
        guard !text.isEmpty else { return 0 }
        return text
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .count
    }

    private func copyTrace(_ text: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)

        copyResetTask?.cancel()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            isCopied = true
        }
        copyResetTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(1600))
            guard !Task.isCancelled else { return }
            isCopied = false
        }
    }
}
