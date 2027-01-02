import AppKit
import PlumeAppCore
import PlumeComposeKit
import PlumeModels
import SwiftUI

// MARK: - Collapsible Reasoning Trace Card

package struct ComposeFollowUpSequenceReasoningCardView: View {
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
        reasoningText: String, isReasoningActive: Bool, ttftMs: Int?, elapsedMs: Int,
        charsPerSecond: Double, glossaryInjectedCount: Int, localeCode: String, isExpanded: Binding<Bool>
    ) {
        self.reasoningText = reasoningText; self.isReasoningActive = isReasoningActive
        self.ttftMs = ttftMs; self.elapsedMs = elapsedMs
        self.charsPerSecond = charsPerSecond; self.glossaryInjectedCount = glossaryInjectedCount
        self.localeCode = localeCode; self._isExpanded = isExpanded
    }

    private func l(_ key: String) -> String {
        ComposeFollowUpSequenceL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        ComposeFollowUpSequenceL10n.formatArgs(key, localeCode: localeCode, arguments: args)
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

                        Text(isReasoningActive ? l("compose_seq.reasoning.live") : l("compose_seq.reasoning.title"))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.semibold)
                            .foregroundStyle(isReasoningActive ? palette.accentAi : palette.inkSecondary)

                        if !trimmed.isEmpty {
                            Text(lf("compose_seq.reasoning.chars_fmt", Int64(trimmed.count)))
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

                telemetryChip(l("compose_seq.hud.ttft"), ttftMs.map { "\($0) ms" } ?? "--", tint: palette.accentPrimary)
                telemetryChip(l("compose_seq.hud.elapsed"), elapsedLabel, tint: palette.inkSecondary)
                telemetryChip(l("compose_seq.hud.speed"), speedLabel, tint: palette.accentAi)

                if glossaryInjectedCount > 0 {
                    Text(lf("compose_seq.hud.glossary_fmt", Int64(glossaryInjectedCount)))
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
                            Text(isCopied ? l("compose_seq.reasoning.copied") : l("compose_seq.reasoning.copy"))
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
                .frame(minHeight: 54, maxHeight: 120)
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
            isCopied = false
        }
    }
}

// MARK: - Live Stream Preview Card

package struct ComposeFollowUpSequenceStreamPreviewCardView: View {
    package let streamedText: String
    package let isStreaming: Bool
    package let localeCode: String

    @Environment(\.plumePalette) private var palette

    package init(streamedText: String, isStreaming: Bool, localeCode: String) {
        self.streamedText = streamedText
        self.isStreaming = isStreaming
        self.localeCode = localeCode
    }

    private func l(_ key: String) -> String {
        ComposeFollowUpSequenceL10n.string(key, localeCode: localeCode)
    }

    package var body: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: PlumeMetrics.space3, leading: PlumeMetrics.space3, bottom: PlumeMetrics.space3, trailing: PlumeMetrics.space3),
            elevation: .card, borderColor: palette.accentAi.opacity(0.28)
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                HStack(spacing: 6) {
                    ProgressView().controlSize(.mini)
                    Text(l("compose_seq.preview.title"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                    Spacer(minLength: 4)
                    Text(l("compose_seq.preview.streaming_badge"))
                        .plumeFont(PlumeTypography.keycap)
                        .foregroundStyle(palette.accentAi)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(palette.accentAiSoft))
                }

                let previewTail = streamedText.count > 680 ? String(streamedText.suffix(680)) : streamedText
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

// MARK: - Fact Guard Summary Strip

package struct ComposeFollowUpSequenceFactGuardBarView: View {
    package let factGuard: FollowUpSequenceFactGuard
    package let localeCode: String

    @Environment(\.plumePalette) private var palette

    package init(factGuard: FollowUpSequenceFactGuard, localeCode: String) {
        self.factGuard = factGuard
        self.localeCode = localeCode
    }

    private func l(_ key: String) -> String {
        ComposeFollowUpSequenceL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        ComposeFollowUpSequenceL10n.formatArgs(key, localeCode: localeCode, arguments: args)
    }

    package var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        let isOk = factGuard.isConsistent
        let tint = factGuard.sourceAnchors.isEmpty
            ? palette.inkSecondary
            : (isOk ? palette.accentSuccess : palette.accentWarning)
        let bg = factGuard.sourceAnchors.isEmpty
            ? palette.surfaceCard
            : (isOk ? palette.accentSuccessSoft : palette.accentWarningSoft)

        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: factGuard.sourceAnchors.isEmpty ? "number.square" : (isOk ? "checkmark.shield.fill" : "exclamationmark.triangle.fill"))
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(tint)

            if factGuard.sourceAnchors.isEmpty {
                Text(l("compose_seq.fact_guard.none"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
            } else if isOk {
                Text(lf("compose_seq.fact_guard.consistent_fmt", Int64(factGuard.sourceAnchors.count)))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary)
            } else {
                Text(lf("compose_seq.fact_guard.missing_fmt", Int64(factGuard.missingAnchors.count), factGuard.missingAnchors.joined(separator: ", ")))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary)
            }

            Spacer(minLength: 4)

            if !factGuard.sourceAnchors.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 5) {
                        ForEach(factGuard.sourceAnchors, id: \.self) { anchor in
                            let missing = factGuard.missingAnchors.contains(anchor)
                            Text(anchor)
                                .plumeFont(PlumeTypography.keycap)
                                .foregroundStyle(missing ? palette.accentWarning : palette.accentSuccess)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(palette.surfaceCard))
                                .overlay(
                                    Capsule().strokeBorder(
                                        (missing ? palette.accentWarning : palette.accentSuccess).opacity(0.35),
                                        lineWidth: 1
                                    )
                                )
                        }
                    }
                }
                .frame(maxWidth: 320)
            }
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, PlumeMetrics.space2)
        .background(shape.fill(bg))
        .overlay(shape.strokeBorder(tint.opacity(0.28), lineWidth: 1))
    }
}

// MARK: - Timeline Step Card (Editable Target + Back-Translation + Cultural Meter)

package struct ComposeFollowUpSequenceStepCardView: View {
    @Binding package var step: FollowUpSequenceStep
    package let isLastStep: Bool
    package let isStreaming: Bool
    package let localeCode: String
    package let onApplyToDraft: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isExpanded: Bool = true
    @State private var showBackTranslation: Bool = true
    @State private var isCopied: Bool = false
    @State private var copyTask: Task<Void, Never>? = nil

    package init(
        step: Binding<FollowUpSequenceStep>, isLastStep: Bool, isStreaming: Bool,
        localeCode: String, onApplyToDraft: @escaping () -> Void
    ) {
        self._step = step; self.isLastStep = isLastStep; self.isStreaming = isStreaming
        self.localeCode = localeCode; self.onApplyToDraft = onApplyToDraft
    }

    private func l(_ key: String) -> String {
        ComposeFollowUpSequenceL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        ComposeFollowUpSequenceL10n.formatArgs(key, localeCode: localeCode, arguments: args)
    }

    private var pressureTint: Color {
        switch step.pressureLevel {
        case .low: palette.accentSuccess
        case .moderate: palette.accentWarning
        case .firm: palette.accentPrimary
        }
    }

    private var pressureSoft: Color {
        switch step.pressureLevel {
        case .low: palette.accentSuccessSoft
        case .moderate: palette.accentWarningSoft
        case .firm: palette.accentPrimarySoft
        }
    }

    private var stepBadgeLabel: String {
        if step.dayOffset <= 0 {
            return lf("compose_seq.card.step_day0_fmt", Int64(step.stepIndex))
        }
        return lf("compose_seq.card.step_dayn_fmt", Int64(step.stepIndex), Int64(step.dayOffset))
    }

    package var body: some View {
        HStack(alignment: .top, spacing: PlumeMetrics.space2 + 2) {
            timelineRail

            PlumeGlassCard(
                cornerRadius: PlumeMetrics.radiusMd,
                padding: EdgeInsets(top: PlumeMetrics.space3, leading: PlumeMetrics.space3, bottom: PlumeMetrics.space3, trailing: PlumeMetrics.space3),
                elevation: .card, accentBarColor: pressureTint, borderColor: palette.borderSubtle
            ) {
                VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                    cardHeader

                    if isExpanded {
                        editableTargetSection

                        if showBackTranslation && !step.backTranslation.isEmpty {
                            backTranslationSection
                        }

                        if !step.culturalTip.isEmpty {
                            culturalTipRow
                        }

                        cardActionsRow
                    }
                }
            }
        }
        .onDisappear {
            copyTask?.cancel()
            copyTask = nil
        }
    }

    private var timelineRail: some View {
        VStack(spacing: 4) {
            ZStack {
                Circle()
                    .fill(pressureSoft)
                    .frame(width: 24, height: 24)
                Circle()
                    .strokeBorder(pressureTint.opacity(0.65), lineWidth: 1.5)
                    .frame(width: 24, height: 24)
                Text("\(step.stepIndex)")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(pressureTint)
            }
            .padding(.top, 10)

            if !isLastStep {
                Rectangle()
                    .fill(palette.borderStrong.opacity(0.55))
                    .frame(width: 1.5)
                    .frame(maxHeight: .infinity)
            }
        }
        .frame(width: 26)
    }

    private var cardHeader: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Text(stepBadgeLabel)
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .foregroundStyle(palette.accentAi)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Capsule().fill(palette.accentAiSoft))

            Text(step.roleLabel)
                .plumeFont(PlumeTypography.callout)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)

            Spacer(minLength: 4)

            if !step.recommendedWindow.isEmpty {
                ComposeFollowUpSequencePillBadge(
                    text: step.recommendedWindow,
                    icon: "clock",
                    fg: palette.inkSecondary,
                    bg: palette.surfaceSubtle
                )
            }

            ComposeFollowUpSequencePillBadge(
                text: step.pressureLevel.localizedTitle(localeCode: localeCode),
                icon: step.pressureLevel.sfSymbol,
                fg: pressureTint,
                bg: pressureSoft
            )

            Button {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    isExpanded.toggle()
                }
            } label: {
                Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(palette.inkTertiary)
                    .frame(width: 22, height: 22)
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()
            .help(isExpanded ? l("compose_seq.card.collapse") : l("compose_seq.card.expand"))
        }
    }

    private var editableTargetSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            VStack(alignment: .leading, spacing: 3) {
                Text(l("compose_seq.card.subject_label"))
                    .plumeFont(PlumeTypography.keycap)
                    .foregroundStyle(palette.inkTertiary)
                TextField("", text: $step.subject)
                    .textFieldStyle(.plain)
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text(l("compose_seq.card.body_label"))
                        .plumeFont(PlumeTypography.keycap)
                        .foregroundStyle(palette.inkTertiary)
                    Spacer()
                    if !step.backTranslation.isEmpty {
                        Button {
                            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                                showBackTranslation.toggle()
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: showBackTranslation ? "eye.fill" : "eye.slash")
                                    .font(.system(size: 10, weight: .medium))
                                Text(l("compose_seq.card.back_translation"))
                                    .plumeFont(PlumeTypography.timestamp)
                            }
                            .foregroundStyle(palette.inkSecondary)
                        }
                        .buttonStyle(.plain)
                        .focusEffectDisabled()
                    }
                }

                TextEditor(text: $step.body)
                    .font(.system(size: 12.5))
                    .foregroundStyle(palette.inkPrimary)
                    .scrollContentBackground(.hidden)
                    .padding(6)
                    .frame(minHeight: 84, maxHeight: 150)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
        }
    }

    private var backTranslationSection: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(l("compose_seq.card.back_translation"))
                .plumeFont(PlumeTypography.keycap)
                .foregroundStyle(palette.inkTertiary)
            Text(step.backTranslation)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, PlumeMetrics.space2 + 2)
        .padding(.vertical, PlumeMetrics.space2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .fill(palette.accentAiSoft.opacity(palette.isDark ? 0.35 : 0.45))
        )
    }

    private var culturalTipRow: some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: "globe.asia.australia")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(palette.accentPrimary)
                .padding(.top, 1.5)
            Text("\(l("compose_seq.card.cultural_tip")): \(step.culturalTip)")
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var cardActionsRow: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Button {
                onApplyToDraft()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "text.insert")
                        .font(.system(size: 10.5, weight: .semibold))
                    Text(l("compose_seq.card.apply_step"))
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .focusEffectDisabled()
            .disabled(isStreaming)

            Spacer(minLength: 4)

            Button {
                copyStep()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: isCopied ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 10.5, weight: .semibold))
                    Text(isCopied ? l("compose_seq.card.copied_step") : l("compose_seq.card.copy_step"))
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .focusEffectDisabled()
        }
    }

    private func copyStep() {
        let payload = "\(step.subject)\n\n\(step.body)"
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !payload.isEmpty else { return }
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(payload, forType: .string)
        copyTask?.cancel()
        isCopied = true
        copyTask = Task {
            try? await Task.sleep(for: .milliseconds(1500))
            guard !Task.isCancelled else { return }
            isCopied = false
        }
    }
}

// MARK: - Shared Pill, Banner & Empty State Helpers

package struct ComposeFollowUpSequencePillBadge: View {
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

package struct ComposeFollowUpSequenceNoticeBannerView: View {
    package let icon: String
    package let title: String
    package let subtitle: String?
    package let tint: Color
    package let bg: Color
    package let openSettingsLabel: String?
    package let onOpenSettings: (() -> Void)?

    @Environment(\.plumePalette) private var palette

    package init(
        icon: String, title: String, subtitle: String? = nil, tint: Color, bg: Color,
        openSettingsLabel: String? = nil, onOpenSettings: (() -> Void)? = nil
    ) {
        self.icon = icon; self.title = title; self.subtitle = subtitle; self.tint = tint
        self.bg = bg; self.openSettingsLabel = openSettingsLabel; self.onOpenSettings = onOpenSettings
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

package struct ComposeFollowUpSequenceEmptyStateView: View {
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
            padding: EdgeInsets(top: PlumeMetrics.space5, leading: PlumeMetrics.space4, bottom: PlumeMetrics.space5, trailing: PlumeMetrics.space4),
            elevation: .flat, borderColor: palette.borderSubtle
        ) {
            VStack(spacing: PlumeMetrics.space2) {
                Image(systemName: "arrow.triangle.2.circlepath")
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
                    .frame(maxWidth: 540)
            }
            .frame(maxWidth: .infinity)
        }
    }
}
