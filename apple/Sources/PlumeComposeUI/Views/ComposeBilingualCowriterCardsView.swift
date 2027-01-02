import AppKit
import PlumeAppCore
import PlumeComposeKit
import PlumeModels
import SwiftUI

// MARK: - Collapsible Responses API Reasoning Trace Card

/// Displays live or completed Responses API thinking/reasoning traces with TTFT/speed
/// telemetry pills and one-click trace copy.
package struct ComposeBilingualCowriterReasoningCardView: View {
    package let reasoningText: String
    package let isReasoningActive: Bool
    package let ttftMs: Int?
    package let elapsedMs: Int
    package let charsPerSecond: Double
    package let glossaryInjectedCount: Int
    package let localeCode: String
    @Binding package var isExpanded: Bool

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isCopied: Bool = false
    @State private var copyResetTask: Task<Void, Never>? = nil

    package init(
        reasoningText: String,
        isReasoningActive: Bool,
        ttftMs: Int?,
        elapsedMs: Int,
        charsPerSecond: Double,
        glossaryInjectedCount: Int,
        localeCode: String,
        isExpanded: Binding<Bool>
    ) {
        self.reasoningText = reasoningText
        self.isReasoningActive = isReasoningActive
        self.ttftMs = ttftMs
        self.elapsedMs = elapsedMs
        self.charsPerSecond = charsPerSecond
        self.glossaryInjectedCount = glossaryInjectedCount
        self.localeCode = localeCode
        self._isExpanded = isExpanded
    }

    private func l(_ key: String) -> String {
        ComposeBilingualCowriterL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        ComposeBilingualCowriterL10n.formatArgs(key, localeCode: localeCode, arguments: args)
    }

    private var trimmed: String {
        reasoningText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var elapsedLabel: String {
        guard elapsedMs > 0 else { return "--" }
        if elapsedMs < 1000 { return "\(elapsedMs) ms" }
        return String(format: "%.1fs", Double(elapsedMs) / 1000.0)
    }

    private var speedLabel: String {
        guard charsPerSecond > 0.1 else { return "--" }
        return String(format: "%.0f c/s", charsPerSecond)
    }

    package var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: PlumeMetrics.space2) {
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        isExpanded.toggle()
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(palette.inkTertiary)
                            .frame(width: 10)

                        if isReasoningActive {
                            Circle()
                                .fill(palette.accentAi)
                                .frame(width: 7, height: 7)
                        } else {
                            Image(systemName: "brain.head.profile")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(palette.accentAi)
                        }

                        Text(isReasoningActive ? l("cowriter.reasoning.live") : l("cowriter.reasoning.title"))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.semibold)
                            .foregroundStyle(isReasoningActive ? palette.accentAi : palette.inkSecondary)

                        if !trimmed.isEmpty {
                            Text(lf("cowriter.reasoning.chars_fmt", Int64(trimmed.count)))
                                .plumeFont(PlumeTypography.timestamp)
                                .foregroundStyle(palette.inkTertiary)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1.5)
                                .background(Capsule().fill(palette.surfaceCard))
                                .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1))
                        }

                        Spacer(minLength: PlumeMetrics.space2)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()

                telemetryChip(l("cowriter.hud.ttft"), ttftMs.map { "\($0) ms" } ?? "--", tint: palette.accentPrimary)
                telemetryChip(l("cowriter.hud.elapsed"), elapsedLabel, tint: palette.inkSecondary)
                telemetryChip(l("cowriter.hud.speed"), speedLabel, tint: palette.accentAi)

                if glossaryInjectedCount > 0 {
                    Text(lf("cowriter.hud.glossary_fmt", Int64(glossaryInjectedCount)))
                        .plumeFont(PlumeTypography.keycap)
                        .foregroundStyle(palette.accentSuccess)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(palette.accentSuccessSoft))
                }

                if !trimmed.isEmpty {
                    Button {
                        copyTrace()
                    } label: {
                        HStack(spacing: 3.5) {
                            Image(systemName: isCopied ? "checkmark" : "doc.on.doc")
                                .font(.system(size: 9.5, weight: .semibold))
                            Text(isCopied ? l("cowriter.reasoning.copied") : l("cowriter.reasoning.copy"))
                                .plumeFont(PlumeTypography.timestamp)
                        }
                        .foregroundStyle(isCopied ? palette.accentSuccess : palette.inkSecondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .background(Capsule().fill(palette.surfaceCard))
                        .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1))
                    }
                    .buttonStyle(PlumePressButtonStyle())
                    .focusEffectDisabled()
                }
            }
            .padding(.horizontal, PlumeMetrics.space3)
            .padding(.vertical, PlumeMetrics.space2)

            if isExpanded && !trimmed.isEmpty {
                Divider().overlay(palette.borderSubtle)
                ScrollView {
                    Text(trimmed + (isReasoningActive ? " ▍" : ""))
                        .font(.system(size: 11.5, weight: .regular, design: .monospaced))
                        .lineSpacing(3)
                        .foregroundStyle(palette.inkSecondary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(PlumeMetrics.space3)
                }
                .frame(minHeight: 54, maxHeight: 132)
                .background(palette.surfaceSubtle.opacity(0.65))
            }
        }
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.accentAi.opacity(isReasoningActive ? 0.42 : 0.20), lineWidth: 1))
        .onDisappear {
            copyResetTask?.cancel()
            copyResetTask = nil
        }
    }

    private func telemetryChip(_ label: String, _ value: String, tint: Color) -> some View {
        HStack(spacing: 3) {
            Text(label)
                .plumeFont(PlumeTypography.keycap)
                .foregroundStyle(palette.inkTertiary)
            Text(value)
                .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                .foregroundStyle(tint)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(Capsule().fill(palette.surfaceSubtle))
    }

    private func copyTrace() {
        guard !trimmed.isEmpty else { return }
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(trimmed, forType: .string)
        copyResetTask?.cancel()
        isCopied = true
        copyResetTask = Task {
            try? await Task.sleep(for: .milliseconds(1500))
            guard !Task.isCancelled else { return }
            await MainActor.run { isCopied = false }
        }
    }
}

// MARK: - Live Streaming Output Preview Card

/// Shows real-time arriving tokens and grounding notes while structured JSON cards are still forming.
package struct ComposeBilingualCowriterStreamPreviewCardView: View {
    package let streamedText: String
    package let contextNotes: [String]
    package let isStreaming: Bool
    package let localeCode: String

    @Environment(\.plumePalette) private var palette

    package init(
        streamedText: String,
        contextNotes: [String],
        isStreaming: Bool,
        localeCode: String
    ) {
        self.streamedText = streamedText
        self.contextNotes = contextNotes
        self.isStreaming = isStreaming
        self.localeCode = localeCode
    }

    private func l(_ key: String) -> String {
        ComposeBilingualCowriterL10n.string(key, localeCode: localeCode)
    }

    package var body: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(
                top: PlumeMetrics.space3,
                leading: PlumeMetrics.space3,
                bottom: PlumeMetrics.space3,
                trailing: PlumeMetrics.space3
            ),
            elevation: .card,
            borderColor: palette.accentAi.opacity(0.28)
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                HStack(spacing: 6) {
                    ProgressView().controlSize(.mini)
                    Text(l("cowriter.preview.title"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                    Spacer(minLength: 4)
                    Text(l("cowriter.preview.streaming_badge"))
                        .plumeFont(PlumeTypography.keycap)
                        .foregroundStyle(palette.accentAi)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(palette.accentAiSoft))
                }

                if !contextNotes.isEmpty {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(l("cowriter.preview.notes_label"))
                            .plumeFont(PlumeTypography.keycap)
                            .foregroundStyle(palette.inkTertiary)
                        ForEach(contextNotes, id: \.self) { note in
                            HStack(spacing: 5) {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.system(size: 9.5))
                                    .foregroundStyle(palette.accentSuccess)
                                Text(note)
                                    .plumeFont(PlumeTypography.caption)
                                    .foregroundStyle(palette.inkSecondary)
                            }
                        }
                    }
                }

                let previewTail = streamedText.count > 720
                    ? String(streamedText.suffix(720))
                    : streamedText
                if !previewTail.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text(previewTail + (isStreaming ? " ▍" : ""))
                        .font(.system(size: 11.5, weight: .regular, design: .monospaced))
                        .foregroundStyle(palette.inkSecondary)
                        .lineSpacing(3)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(PlumeMetrics.space2)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                .fill(palette.surfaceSubtle)
                        )
                }
            }
        }
    }
}

// MARK: - Bilingual Continuation Card

/// Displays one idiomatic continuation paragraph with native back-translation gloss,
/// preserved glossary/fact pills, and signature-safe Append / Replace Last / Copy actions.
package struct ComposeBilingualCowriterOptionCardView: View {
    package let option: CowriterContinuationOption
    package let localeCode: String
    package let isStreaming: Bool
    package let onAppend: () -> Void
    package let onReplaceLast: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showBackGloss: Bool = true
    @State private var isCopied: Bool = false
    @State private var copyTask: Task<Void, Never>? = nil

    package init(
        option: CowriterContinuationOption,
        localeCode: String,
        isStreaming: Bool,
        onAppend: @escaping () -> Void,
        onReplaceLast: @escaping () -> Void
    ) {
        self.option = option
        self.localeCode = localeCode
        self.isStreaming = isStreaming
        self.onAppend = onAppend
        self.onReplaceLast = onReplaceLast
    }

    private func l(_ key: String) -> String {
        ComposeBilingualCowriterL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        ComposeBilingualCowriterL10n.formatArgs(key, localeCode: localeCode, arguments: args)
    }

    private var styleTint: Color {
        switch option.style {
        case .direct: palette.accentPrimary
        case .actionBridge: palette.accentAi
        case .warmClosing: palette.accentSuccess
        }
    }

    private var styleSoft: Color {
        switch option.style {
        case .direct: palette.accentPrimarySoft
        case .actionBridge: palette.accentAiSoft
        case .warmClosing: palette.accentSuccessSoft
        }
    }

    package var body: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(
                top: PlumeMetrics.space3,
                leading: PlumeMetrics.space3,
                bottom: PlumeMetrics.space3,
                trailing: PlumeMetrics.space3
            ),
            elevation: .card,
            accentBarColor: styleTint,
            borderColor: palette.borderSubtle
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                headerRow

                Text(option.targetText)
                    .plumeFont(PlumeTypography.body)
                    .foregroundStyle(palette.inkPrimary)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(PlumeMetrics.space2 + 2)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(palette.surfaceSubtle)
                    )
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .strokeBorder(palette.borderSubtle, lineWidth: 1)
                    )

                if !option.nativeBackGloss.isEmpty {
                    backGlossSection
                }

                if !option.preservedTerms.isEmpty || !option.preservedNumbers.isEmpty {
                    preservationPillsRow
                }

                actionsRow
            }
        }
        .onDisappear {
            copyTask?.cancel()
            copyTask = nil
        }
    }

    private var headerRow: some View {
        HStack(spacing: PlumeMetrics.space2) {
            HStack(spacing: 5) {
                Image(systemName: option.style.sfSymbol)
                    .font(.system(size: 11, weight: .semibold))
                Text(option.style.localizedTitle(localeCode: localeCode))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
            }
            .foregroundStyle(styleTint)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(styleSoft))

            if option.title != option.style.localizedTitle(localeCode: localeCode) {
                Text(option.title)
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            if !option.nativeBackGloss.isEmpty {
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        showBackGloss.toggle()
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: showBackGloss ? "eye.fill" : "eye.slash")
                            .font(.system(size: 10, weight: .medium))
                        Text(l("cowriter.card.back_gloss_title"))
                            .plumeFont(PlumeTypography.timestamp)
                    }
                    .foregroundStyle(palette.inkSecondary)
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
            }
        }
    }

    @ViewBuilder
    private var backGlossSection: some View {
        if showBackGloss {
            VStack(alignment: .leading, spacing: 4) {
                Text(l("cowriter.card.back_gloss_title"))
                    .plumeFont(PlumeTypography.keycap)
                    .foregroundStyle(palette.inkTertiary)
                Text(option.nativeBackGloss)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                if !option.rationale.isEmpty {
                    Text("\(l("cowriter.card.rationale_title")): \(option.rationale)")
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, PlumeMetrics.space2 + 2)
            .padding(.vertical, PlumeMetrics.space2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(styleSoft.opacity(palette.isDark ? 0.35 : 0.45))
            )
        }
    }

    private var preservationPillsRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                if !option.preservedTerms.isEmpty {
                    let joined = option.preservedTerms.joined(separator: ", ")
                    preservationBadge(
                        icon: "lock.doc",
                        text: lf("cowriter.card.preserved_terms_fmt", joined),
                        tint: palette.accentPrimary,
                        bg: palette.accentPrimarySoft
                    )
                }
                if !option.preservedNumbers.isEmpty {
                    let joined = option.preservedNumbers.joined(separator: ", ")
                    preservationBadge(
                        icon: "number.square",
                        text: lf("cowriter.card.preserved_numbers_fmt", joined),
                        tint: palette.accentSuccess,
                        bg: palette.accentSuccessSoft
                    )
                }
            }
        }
    }

    private func preservationBadge(icon: String, text: String, tint: Color, bg: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .semibold))
            Text(text)
                .plumeFont(PlumeTypography.keycap)
                .lineLimit(1)
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(Capsule().fill(bg))
    }

    private var actionsRow: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Button {
                onAppend()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "text.append")
                        .font(.system(size: 10.5, weight: .semibold))
                    Text(l("cowriter.action.append"))
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .focusEffectDisabled()
            .disabled(isStreaming)

            Button {
                onReplaceLast()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.system(size: 10.5, weight: .semibold))
                    Text(l("cowriter.action.replace_last"))
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .focusEffectDisabled()
            .disabled(isStreaming)

            Spacer(minLength: 4)

            Button {
                copyTargetText()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: isCopied ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 10.5, weight: .semibold))
                    Text(isCopied ? l("cowriter.action.copied") : l("cowriter.action.copy"))
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .focusEffectDisabled()
        }
    }

    private func copyTargetText() {
        let trimmed = option.targetText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(trimmed, forType: .string)
        copyTask?.cancel()
        isCopied = true
        copyTask = Task {
            try? await Task.sleep(for: .milliseconds(1500))
            guard !Task.isCancelled else { return }
            await MainActor.run { isCopied = false }
        }
    }
}

// MARK: - Notice Banner, Empty State & Pill Helpers

package struct ComposeBilingualCowriterPillBadge: View {
    package let text: String
    package let icon: String
    package let fg: Color
    package let bg: Color

    package init(text: String, icon: String, fg: Color, bg: Color) {
        self.text = text
        self.icon = icon
        self.fg = fg
        self.bg = bg
    }

    package var body: some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .semibold))
            Text(text)
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.medium)
                .lineLimit(1)
        }
        .foregroundStyle(fg)
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(Capsule().fill(bg))
    }
}

package struct ComposeBilingualCowriterNoticeBannerView: View {
    package let icon: String
    package let title: String
    package let subtitle: String?
    package let tint: Color
    package let bg: Color
    package let openSettingsLabel: String?
    package let onOpenSettings: (() -> Void)?

    @Environment(\.plumePalette) private var palette

    package init(
        icon: String,
        title: String,
        subtitle: String? = nil,
        tint: Color,
        bg: Color,
        openSettingsLabel: String? = nil,
        onOpenSettings: (() -> Void)? = nil
    ) {
        self.icon = icon
        self.title = title
        self.subtitle = subtitle
        self.tint = tint
        self.bg = bg
        self.openSettingsLabel = openSettingsLabel
        self.onOpenSettings = onOpenSettings
    }

    package var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        HStack(alignment: .center, spacing: PlumeMetrics.space2 + 2) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(tint)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                if let subtitle {
                    Text(subtitle)
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                }
            }
            Spacer(minLength: 8)
            if let openSettingsLabel, let onOpenSettings {
                Button(openSettingsLabel, action: onOpenSettings)
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    .focusEffectDisabled()
            }
        }
        .padding(PlumeMetrics.space3)
        .background(shape.fill(bg))
        .overlay(shape.strokeBorder(tint.opacity(0.32), lineWidth: 1))
    }
}

package struct ComposeBilingualCowriterEmptyStateView: View {
    package let title: String
    package let subtitle: String

    @Environment(\.plumePalette) private var palette

    package init(title: String, subtitle: String) {
        self.title = title
        self.subtitle = subtitle
    }

    package var body: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(
                top: PlumeMetrics.space5,
                leading: PlumeMetrics.space4,
                bottom: PlumeMetrics.space5,
                trailing: PlumeMetrics.space4
            ),
            elevation: .flat,
            borderColor: palette.borderSubtle
        ) {
            VStack(spacing: PlumeMetrics.space2) {
                Image(systemName: "text.append")
                    .font(.system(size: 24, weight: .medium))
                    .foregroundStyle(palette.accentAi)
                Text(title)
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                Text(subtitle)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 520)
            }
            .frame(maxWidth: .infinity)
        }
    }
}

package struct ComposeBilingualCowriterGoalStripView: View {
    @Binding package var selectedGoal: CowriterContinuationGoal
    package let isDisabled: Bool
    package let localeCode: String

    @Environment(\.plumePalette) private var palette

    package init(
        selectedGoal: Binding<CowriterContinuationGoal>,
        isDisabled: Bool,
        localeCode: String
    ) {
        self._selectedGoal = selectedGoal
        self.isDisabled = isDisabled
        self.localeCode = localeCode
    }

    package var body: some View {
        HStack(spacing: PlumeMetrics.space2) {
            ForEach(CowriterContinuationGoal.allCases) { goal in
                let isSelected = selectedGoal == goal
                let chipShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                Button {
                    selectedGoal = goal
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: goal.sfSymbol)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(isSelected ? palette.accentAi : palette.inkSecondary)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(goal.localizedTitle(localeCode: localeCode))
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(isSelected ? .semibold : .medium)
                                .foregroundStyle(isSelected ? palette.inkPrimary : palette.inkSecondary)
                            Text(goal.localizedSubtitle(localeCode: localeCode))
                                .plumeFont(PlumeTypography.keycap)
                                .foregroundStyle(palette.inkTertiary)
                                .lineLimit(1)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6)
                    .background(chipShape.fill(isSelected ? palette.accentAiSoft : palette.surfaceSubtle))
                    .overlay(
                        chipShape.strokeBorder(
                            isSelected ? palette.accentAi.opacity(0.45) : palette.borderSubtle,
                            lineWidth: 1
                        )
                    )
                }
                .buttonStyle(PlumePressButtonStyle())
                .focusEffectDisabled()
                .disabled(isDisabled)
            }
        }
    }
}
