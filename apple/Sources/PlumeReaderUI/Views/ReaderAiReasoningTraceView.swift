import AppKit
import PlumeAppCore
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// Collapsible Atelier reasoning-trace disclosure card embedded in `MessageDetailView`'s
/// AI Result Card. Displays live Responses API reasoning streams for both AI Summarize
/// (`summarize_reasoning`) and AI Draft Reply (`draft_reply_reasoning`), with a subtle
/// thinking pulse, elapsed timer, step/char badges, kind switcher pill, and 1-click Copy Trace.
package struct ReaderAiReasoningTraceView: View {
    package let messageId: String
    package let localeCode: String

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var selectedKind: ReaderAiReasoningKind = .summary
    @State private var isExpanded: Bool = false
    @State private var autoExpandWhileStreaming: Bool = true
    @State private var userToggledManually: Bool = false
    @State private var isPulsing: Bool = false
    @State private var isCopied: Bool = false
    @State private var copyResetTask: Task<Void, Never>? = nil

    package init(messageId: String, localeCode: String) {
        self.messageId = messageId
        self.localeCode = localeCode
    }

    private var reasoningState: ReaderMessageReasoningState? {
        ReaderAiStreamReasoningHub.shared.state(for: messageId)
    }

    private func resolvedKind(for state: ReaderMessageReasoningState) -> ReaderAiReasoningKind {
        if state.hasSummaryTrace && state.hasDraftTrace {
            return selectedKind
        }
        if state.hasDraftTrace && !state.hasSummaryTrace {
            return .draftReply
        }
        return .summary
    }

    private func s(_ key: String) -> String {
        ReaderAiReasoningL10n.string(key, localeCode: localeCode)
    }

    package var body: some View {
        if let state = reasoningState, state.hasAnyTrace {
            let kind = resolvedKind(for: state)
            let rawText = kind == .summary ? state.summaryReasoning : state.draftReasoning
            let trimmedText = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
            let isActive = kind == .summary ? state.isSummaryReasoningActive : state.isDraftReasoningActive
            let hasBoth = state.hasSummaryTrace && state.hasDraftTrace

            VStack(alignment: .leading, spacing: 0) {
                headerBar(
                    state: state,
                    kind: kind,
                    trimmedText: trimmedText,
                    isActive: isActive,
                    hasBoth: hasBoth
                )

                if isExpanded {
                    Rectangle()
                        .fill(palette.borderSubtle)
                        .frame(height: 1)

                    reasoningBody(trimmedText: trimmedText, isActive: isActive)
                        .transition(
                            PlumeMotion.scaleRevealTransition(anchor: .top, reduceMotion: reduceMotion)
                        )
                }
            }
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                    .fill(palette.surfaceSubtle)
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                    .strokeBorder(
                        isActive
                            ? palette.accentAi.opacity(palette.isDark ? 0.44 : 0.30)
                            : palette.borderSubtle,
                        lineWidth: 1
                    )
            )
            .onAppear {
                if isActive && autoExpandWhileStreaming {
                    isExpanded = true
                }
                updatePulseState(isActive: isActive)
            }
            .onChange(of: messageId) { _, _ in
                userToggledManually = false
                isCopied = false
                if let next = reasoningState {
                    let nextKind = resolvedKind(for: next)
                    let nextActive = nextKind == .summary
                        ? next.isSummaryReasoningActive
                        : next.isDraftReasoningActive
                    isExpanded = nextActive && autoExpandWhileStreaming
                    updatePulseState(isActive: nextActive)
                } else {
                    isExpanded = false
                    updatePulseState(isActive: false)
                }
            }
            .onChange(of: state.isSummaryReasoningActive) { wasActive, nowActive in
                handleActiveTransition(
                    wasActive: wasActive,
                    nowActive: nowActive,
                    targetKind: .summary
                )
            }
            .onChange(of: state.isDraftReasoningActive) { wasActive, nowActive in
                handleActiveTransition(
                    wasActive: wasActive,
                    nowActive: nowActive,
                    targetKind: .draftReply
                )
            }
            .onDisappear {
                copyResetTask?.cancel()
                copyResetTask = nil
            }
        }
    }

    // MARK: - Header Bar

    private func headerBar(
        state: ReaderMessageReasoningState,
        kind: ReaderAiReasoningKind,
        trimmedText: String,
        isActive: Bool,
        hasBoth: Bool
    ) -> some View {
        let titleKey: String = {
            switch (kind, isActive) {
            case (.summary, true): return "reasoning.live.summary"
            case (.summary, false): return "reasoning.title.summary"
            case (.draftReply, true): return "reasoning.live.draft"
            case (.draftReply, false): return "reasoning.title.draft"
            }
        }()
        let stepCount = countSteps(in: trimmedText)

        return HStack(spacing: 6) {
            Button {
                userToggledManually = true
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    isExpanded.toggle()
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                        .font(.system(size: 8.5, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)
                        .frame(width: 9)

                    ZStack {
                        if isActive {
                            Circle()
                                .fill(palette.accentAi)
                                .frame(width: 6.5, height: 6.5)
                                .opacity(isPulsing ? 0.32 : 1.0)
                        } else {
                            Image(systemName: "brain.head.profile")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(palette.accentAi)
                        }
                    }
                    .frame(width: 12, height: 12)

                    Text(s(titleKey))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(isActive ? palette.accentAi : palette.inkSecondary)
                        .lineLimit(1)

                    elapsedBadge(state: state, kind: kind, isActive: isActive)

                    if !trimmedText.isEmpty {
                        Text(metricsBadgeText(steps: stepCount, chars: trimmedText.count))
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkTertiary)
                            .padding(.horizontal, 5.5)
                            .padding(.vertical, 1.5)
                            .background(Capsule().fill(palette.surfaceCard))
                            .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1))
                            .fixedSize()
                    }

                    Spacer(minLength: 4)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()

            if hasBoth {
                kindSwitcherPill(activeKind: kind)
            }

            Button {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    autoExpandWhileStreaming.toggle()
                    if autoExpandWhileStreaming && isActive {
                        isExpanded = true
                    }
                }
            } label: {
                Image(systemName: autoExpandWhileStreaming ? "bolt.circle.fill" : "bolt.circle")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(autoExpandWhileStreaming ? palette.accentAi : palette.inkTertiary)
                    .frame(width: 20, height: 20)
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
            .help(s(autoExpandWhileStreaming ? "reasoning.action.auto_expand_on" : "reasoning.action.auto_expand_off"))
            .accessibilityLabel(
                s(autoExpandWhileStreaming ? "reasoning.action.auto_expand_on" : "reasoning.action.auto_expand_off")
            )

            if !trimmedText.isEmpty {
                Button {
                    copyTrace(trimmedText)
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: isCopied ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(isCopied ? palette.accentSuccess : palette.inkSecondary)
                        Text(s(isCopied ? "reasoning.action.copied" : "reasoning.action.copy"))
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
                .help(s("reasoning.action.copy_help"))
            }

            Text(s(isExpanded ? "reasoning.action.collapse" : "reasoning.action.expand"))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)
                .onTapGesture {
                    userToggledManually = true
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        isExpanded.toggle()
                    }
                }
        }
        .padding(.horizontal, PlumeMetrics.space3 - 2)
        .padding(.vertical, 6.5)
    }

    @ViewBuilder
    private func elapsedBadge(
        state: ReaderMessageReasoningState,
        kind: ReaderAiReasoningKind,
        isActive: Bool
    ) -> some View {
        if isActive {
            TimelineView(.periodic(from: .now, by: 0.25)) { context in
                let ms = kind == .summary
                    ? state.liveSummaryElapsedMs(now: context.date)
                    : state.liveDraftElapsedMs(now: context.date)
                elapsedChip(ms: ms, active: true)
            }
        } else {
            let ms = kind == .summary ? state.summaryElapsedMs : state.draftElapsedMs
            if ms > 0 {
                elapsedChip(ms: ms, active: false)
            }
        }
    }

    private func elapsedChip(ms: Int, active: Bool) -> some View {
        Text(ReaderAiReasoningL10n.formatElapsed(ms: ms, localeCode: localeCode))
            .plumeFont(PlumeTypography.timestamp)
            .monospacedDigit()
            .foregroundStyle(active ? palette.accentAi : palette.inkTertiary)
            .padding(.horizontal, 5.5)
            .padding(.vertical, 1.5)
            .background(Capsule().fill(active ? palette.accentAiSoft : palette.surfaceCard))
            .overlay(
                Capsule().strokeBorder(
                    active ? palette.accentAi.opacity(0.28) : palette.borderSubtle,
                    lineWidth: 1
                )
            )
            .fixedSize()
    }

    private func kindSwitcherPill(activeKind: ReaderAiReasoningKind) -> some View {
        HStack(spacing: 2) {
            ForEach(ReaderAiReasoningKind.allCases) { kind in
                let isSelected = kind == activeKind
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        selectedKind = kind
                    }
                } label: {
                    Text(s(kind == .summary ? "reasoning.tab.summary" : "reasoning.tab.draft"))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(isSelected ? .semibold : .medium)
                        .foregroundStyle(isSelected ? palette.accentAi : palette.inkTertiary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(
                            Capsule().fill(isSelected ? palette.accentAiSoft : Color.clear)
                        )
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
            }
        }
        .padding(1.5)
        .background(Capsule().fill(palette.surfaceCard))
        .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Body Content

    @ViewBuilder
    private func reasoningBody(trimmedText: String, isActive: Bool) -> some View {
        HStack(alignment: .top, spacing: PlumeMetrics.space2) {
            RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                .fill(palette.accentAi.opacity(palette.isDark ? 0.52 : 0.38))
                .frame(width: 2.5)

            if trimmedText.isEmpty {
                HStack(spacing: 6) {
                    if !reduceMotion {
                        ProgressView()
                            .controlSize(.mini)
                            .scaleEffect(0.72)
                    }
                    Text(s("reasoning.waiting"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkTertiary)
                }
                .padding(.vertical, 2)
            } else if trimmedText.count > 420 {
                ScrollView {
                    traceTextView(trimmedText)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(height: 168)
            } else {
                traceTextView(trimmedText)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.horizontal, PlumeMetrics.space3 - 2)
        .padding(.vertical, PlumeMetrics.space2)
    }

    private func traceTextView(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11.5, weight: .regular, design: .monospaced))
            .lineSpacing(3)
            .foregroundStyle(palette.inkSecondary)
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: - State & Utility Helpers

    private func handleActiveTransition(
        wasActive: Bool,
        nowActive: Bool,
        targetKind: ReaderAiReasoningKind
    ) {
        if !wasActive && nowActive {
            userToggledManually = false
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                selectedKind = targetKind
                if autoExpandWhileStreaming {
                    isExpanded = true
                }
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
        let nonEmptyLines = text
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        return nonEmptyLines.count
    }

    private func metricsBadgeText(steps: Int, chars: Int) -> String {
        if steps > 1 {
            return ReaderAiReasoningL10n.formatted(
                "reasoning.badge.steps_chars",
                localeCode: localeCode,
                Int64(steps),
                Int64(chars)
            )
        }
        return ReaderAiReasoningL10n.formatted(
            "reasoning.badge.chars",
            localeCode: localeCode,
            Int64(chars)
        )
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
