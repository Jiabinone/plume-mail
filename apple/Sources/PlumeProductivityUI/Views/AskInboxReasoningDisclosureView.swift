import AppKit
import PlumeAppCore
import PlumeModels
import PlumeProductivityKit
import SwiftUI

/// Collapsible Atelier reasoning/thinking trace disclosure card displayed above an Ask My Inbox
/// assistant response. Pulses gently while thinking, auto-collapses once the answer finishes
/// streaming, and offers 1-click Copy Reasoning with symmetric EN / ZH-Hans copy.
package struct AskInboxReasoningDisclosureView: View {
    package let reasoning: String
    package let isThinking: Bool
    package let isStreaming: Bool
    package let localeCode: String

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var isExpanded: Bool
    @State private var isPulsing: Bool = false
    @State private var isCopied: Bool = false
    @State private var copyResetTask: Task<Void, Never>? = nil

    package init(
        reasoning: String,
        isThinking: Bool,
        isStreaming: Bool,
        localeCode: String
    ) {
        self.reasoning = reasoning
        self.isThinking = isThinking
        self.isStreaming = isStreaming
        self.localeCode = localeCode
        self._isExpanded = State(initialValue: isThinking || isStreaming)
    }

    private var trimmedReasoning: String {
        reasoning.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    package var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            headerBar

            if isExpanded {
                Rectangle()
                    .fill(palette.borderSubtle)
                    .frame(height: 1)

                reasoningBody
                    .transition(PlumeMotion.scaleRevealTransition(anchor: .top, reduceMotion: reduceMotion))
            }
        }
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                .fill(palette.surfaceSubtle)
        )
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                .strokeBorder(
                    isThinking
                        ? palette.accentAi.opacity(palette.isDark ? 0.42 : 0.28)
                        : palette.borderSubtle,
                    lineWidth: 1
                )
        )
        .onAppear {
            updatePulseState()
        }
        .onChange(of: isThinking) { _, _ in
            updatePulseState()
        }
        .onChange(of: isStreaming) { wasStreaming, nowStreaming in
            if wasStreaming && !nowStreaming {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    isExpanded = false
                }
            }
        }
        .onDisappear {
            copyResetTask?.cancel()
            copyResetTask = nil
        }
    }

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Button {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    isExpanded.toggle()
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)
                        .frame(width: 10)

                    ZStack {
                        if isThinking {
                            Circle()
                                .fill(palette.accentAi)
                                .frame(width: 7, height: 7)
                                .opacity(isPulsing ? 0.35 : 1.0)
                        } else {
                            Image(systemName: "brain.head.profile")
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(palette.accentAi)
                        }
                    }
                    .frame(width: 13, height: 13)

                    Text(
                        AskInboxStreamingL10n.string(
                            isThinking ? "ask_stream.thinking.live" : "ask_stream.thinking.title",
                            localeCode: localeCode
                        )
                    )
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(isThinking ? palette.accentAi : palette.inkSecondary)

                    if !trimmedReasoning.isEmpty {
                        Text(
                            AskInboxStreamingL10n.format(
                                "ask_stream.thinking.chars",
                                localeCode: localeCode,
                                trimmedReasoning.count
                            )
                        )
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1.5)
                        .background(Capsule().fill(palette.surfaceCard))
                        .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1))
                    }

                    Spacer(minLength: PlumeMetrics.space2)

                    Text(
                        AskInboxStreamingL10n.string(
                            isExpanded ? "ask_stream.thinking.collapse" : "ask_stream.thinking.expand",
                            localeCode: localeCode
                        )
                    )
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()

            if !trimmedReasoning.isEmpty {
                Button {
                    copyReasoningToPasteboard()
                } label: {
                    HStack(spacing: 3.5) {
                        Image(systemName: isCopied ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(isCopied ? palette.accentSuccess : palette.inkSecondary)
                        Text(
                            AskInboxStreamingL10n.string(
                                isCopied ? "ask_stream.thinking.copied" : "ask_stream.thinking.copy",
                                localeCode: localeCode
                            )
                        )
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.medium)
                        .foregroundStyle(isCopied ? palette.accentSuccess : palette.inkSecondary)
                    }
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2.5)
                    .background(Capsule().fill(palette.surfaceCard))
                    .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1))
                }
                .buttonStyle(PlumePressButtonStyle())
                .focusEffectDisabled()
                .help(AskInboxStreamingL10n.string("ask_stream.thinking.copy_help", localeCode: localeCode))
            }
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, PlumeMetrics.space2)
    }

    @ViewBuilder
    private var reasoningBody: some View {
        HStack(alignment: .top, spacing: PlumeMetrics.space2 + 2) {
            RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                .fill(palette.accentAi.opacity(palette.isDark ? 0.55 : 0.42))
                .frame(width: 2.5)

            if trimmedReasoning.isEmpty {
                HStack(spacing: PlumeMetrics.space2) {
                    ProgressView()
                        .controlSize(.mini)
                    Text(AskInboxStreamingL10n.string("ask_stream.thinking.waiting", localeCode: localeCode))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkTertiary)
                }
                .padding(.vertical, 2)
            } else if trimmedReasoning.count > 440 {
                ScrollView {
                    reasoningTextView
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(height: 180)
            } else {
                reasoningTextView
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, PlumeMetrics.space2 + 2)
    }

    private var reasoningTextView: some View {
        Text(trimmedReasoning)
            .font(.system(size: 11.5, weight: .regular, design: .monospaced))
            .lineSpacing(3)
            .foregroundStyle(palette.inkSecondary)
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func updatePulseState() {
        guard isThinking && !reduceMotion else {
            isPulsing = false
            return
        }
        withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) {
            isPulsing = true
        }
    }

    private func copyReasoningToPasteboard() {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(trimmedReasoning, forType: .string)

        copyResetTask?.cancel()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            isCopied = true
        }
        copyResetTask = Task {
            try? await Task.sleep(for: .milliseconds(1600))
            guard !Task.isCancelled else { return }
            await MainActor.run {
                isCopied = false
            }
        }
    }
}
