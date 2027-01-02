import PlumeAppCore
import PlumeComposeKit
import PlumeModels
import SwiftUI

/// Compact inline cross-language AI assistant toolbar inside `QuickReplyBarView`.
package struct QuickReplyAiAssistantBarView: View {
    package let state: QuickReplyCrossLangState
    package let hasDraftText: Bool
    package let localeCode: String
    package let onSelectTargetLanguage: (TranslationTargetLanguage) -> Void
    package let onMatchSenderLanguage: () -> Void
    package let onSelectTone: (QuickReplyAiTone) -> Void
    package let onGenerateDraft: () -> Void
    package let onTranslateDraftOnly: () -> Void
    package let onTriggerIntentPreset: (QuickReplyAiIntentPreset) -> Void
    package let onRestoreOriginalNote: () -> Void
    package let onDismissError: () -> Void
    package let onCancelGeneration: (() -> Void)?

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    package init(
        state: QuickReplyCrossLangState,
        hasDraftText: Bool,
        localeCode: String,
        onSelectTargetLanguage: @escaping (TranslationTargetLanguage) -> Void,
        onMatchSenderLanguage: @escaping () -> Void,
        onSelectTone: @escaping (QuickReplyAiTone) -> Void,
        onGenerateDraft: @escaping () -> Void,
        onTranslateDraftOnly: @escaping () -> Void,
        onTriggerIntentPreset: @escaping (QuickReplyAiIntentPreset) -> Void,
        onRestoreOriginalNote: @escaping () -> Void,
        onDismissError: @escaping () -> Void,
        onCancelGeneration: (() -> Void)? = nil
    ) {
        self.state = state
        self.hasDraftText = hasDraftText
        self.localeCode = localeCode
        self.onSelectTargetLanguage = onSelectTargetLanguage
        self.onMatchSenderLanguage = onMatchSenderLanguage
        self.onSelectTone = onSelectTone
        self.onGenerateDraft = onGenerateDraft
        self.onTranslateDraftOnly = onTranslateDraftOnly
        self.onTriggerIntentPreset = onTriggerIntentPreset
        self.onRestoreOriginalNote = onRestoreOriginalNote
        self.onDismissError = onDismissError
        self.onCancelGeneration = onCancelGeneration
    }

    private var canUndoToNote: Bool {
        guard !state.isGenerating,
              let snapshot = state.originalNoteSnapshot,
              state.lastResult != nil else {
            return false
        }
        return !snapshot.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    package var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            controlsRow

            if !hasDraftText && !state.isGenerating {
                intentChipsRow
                    .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
            }

            if let errorMessage = state.errorMessage, !errorMessage.isEmpty {
                errorBanner(errorMessage)
                    .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
            }
        }
    }

    // MARK: - Controls Row

    private var controlsRow: some View {
        PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 5) {
            languageMatchMenu
            toneMenu
            primaryDraftButton

            if state.isGenerating, let onCancelGeneration {
                stopGenerationButton(action: onCancelGeneration)
            }

            if hasDraftText && !state.isGenerating {
                translateOnlyButton
            }

            if canUndoToNote {
                undoNoteButton
            }
        }
    }

    private var languageMatchMenu: some View {
        let isMatched = state.matchesSenderLanguage
        let badgeText = isMatched
            ? QuickReplyCrossLangL10n.format(
                "quick_reply.ai.sender_badge.match",
                localeCode: localeCode,
                state.detectedSenderLanguage.nativeName
            )
            : QuickReplyCrossLangL10n.format(
                "quick_reply.ai.sender_badge.override",
                localeCode: localeCode,
                state.detectedSenderLanguage.nativeName,
                state.selectedTargetLanguage.nativeName
            )
        let pillShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)

        return Menu {
            Button {
                onMatchSenderLanguage()
            } label: {
                let matchTitle = QuickReplyCrossLangL10n.format(
                    "quick_reply.ai.menu.match_sender",
                    localeCode: localeCode,
                    state.detectedSenderLanguage.nativeName
                )
                if isMatched {
                    Label(matchTitle, systemImage: "checkmark")
                } else {
                    Label(matchTitle, systemImage: "globe")
                }
            }

            Divider()

            Section(QuickReplyCrossLangL10n.string("quick_reply.ai.menu.target_section", localeCode: localeCode)) {
                ForEach(TranslationTargetLanguage.allCases) { lang in
                    Button {
                        onSelectTargetLanguage(lang)
                    } label: {
                        if state.selectedTargetLanguage == lang {
                            Label(lang.nativeName, systemImage: "checkmark")
                        } else {
                            Text(lang.nativeName)
                        }
                    }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: isMatched ? "globe.badge.chevron.backward" : "globe")
                    .font(.system(size: 10.5, weight: .semibold))
                Text(badgeText)
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.medium)
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.system(size: 8, weight: .semibold))
                    .opacity(0.75)
            }
            .foregroundStyle(isMatched ? palette.accentPrimary : palette.accentAi)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                pillShape.fill(isMatched ? palette.accentPrimarySoft : palette.accentAiSoft)
            )
            .overlay(
                pillShape.strokeBorder(
                    (isMatched ? palette.accentPrimary : palette.accentAi).opacity(0.28),
                    lineWidth: 1
                )
            )
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .focusEffectDisabled()
        .disabled(state.isGenerating)
        .fixedSize()
    }

    private var toneMenu: some View {
        let pillShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return Menu {
            Section(QuickReplyCrossLangL10n.string("quick_reply.ai.menu.tone_section", localeCode: localeCode)) {
                ForEach(QuickReplyAiTone.allCases) { tone in
                    Button {
                        onSelectTone(tone)
                    } label: {
                        if state.selectedTone == tone {
                            Label(tone.localizedTitle(localeCode: localeCode), systemImage: "checkmark")
                        } else {
                            Label(tone.localizedTitle(localeCode: localeCode), systemImage: tone.sfSymbol)
                        }
                    }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: state.selectedTone.sfSymbol)
                    .font(.system(size: 10, weight: .semibold))
                Text(state.selectedTone.localizedTitle(localeCode: localeCode))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.medium)
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.system(size: 8, weight: .semibold))
                    .foregroundStyle(palette.inkTertiary)
            }
            .foregroundStyle(palette.inkSecondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(pillShape.fill(palette.surfaceSubtle))
            .overlay(pillShape.strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .focusEffectDisabled()
        .disabled(state.isGenerating)
        .fixedSize()
        .help(state.selectedTone.localizedSubtitle(localeCode: localeCode))
    }

    private var primaryDraftButton: some View {
        let title: String = {
            if state.isGenerating {
                let key = state.isStreaming ? "quick_reply.ai.cta.streaming" : "quick_reply.ai.cta.generating"
                return QuickReplyCrossLangL10n.format(
                    key,
                    localeCode: localeCode,
                    state.selectedTargetLanguage.nativeName
                )
            }
            if hasDraftText {
                return QuickReplyCrossLangL10n.format(
                    "quick_reply.ai.cta.note_to_target",
                    localeCode: localeCode,
                    state.selectedTargetLanguage.nativeName
                )
            }
            return QuickReplyCrossLangL10n.string("quick_reply.ai.cta.draft", localeCode: localeCode)
        }()

        let pillShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return Button {
            onGenerateDraft()
        } label: {
            HStack(spacing: 4.5) {
                if state.isGenerating {
                    ProgressView()
                        .controlSize(.mini)
                        .scaleEffect(0.75)
                        .frame(width: 11, height: 11)
                } else {
                    Image(systemName: "sparkles")
                        .font(.system(size: 10.5, weight: .semibold))
                }
                Text(title)
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .lineLimit(1)
            }
            .foregroundStyle(palette.inkOnAccent)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(
                pillShape.fill(state.isGenerating ? palette.accentAi.opacity(0.75) : palette.accentAi)
            )
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
        .focusEffectDisabled()
        .disabled(state.isGenerating)
        .keyboardShortcut("g", modifiers: [.command, .option])
        .fixedSize()
        .help(QuickReplyCrossLangL10n.format(
            "quick_reply.ai.cta.draft_help",
            localeCode: localeCode,
            state.selectedTargetLanguage.nativeName
        ))
    }

    private func stopGenerationButton(action: @escaping () -> Void) -> some View {
        let pillShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: "stop.fill")
                    .font(.system(size: 9, weight: .bold))
                Text(QuickReplyCrossLangL10n.string("quick_reply.ai.cta.stop", localeCode: localeCode))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .lineLimit(1)
            }
            .foregroundStyle(palette.accentDanger)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(pillShape.fill(palette.accentDangerSoft))
            .overlay(pillShape.strokeBorder(palette.accentDanger.opacity(0.32), lineWidth: 1))
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
        .focusEffectDisabled()
        .fixedSize()
        .help(QuickReplyCrossLangL10n.string("quick_reply.ai.cta.stop_help", localeCode: localeCode))
    }

    private var translateOnlyButton: some View {
        let pillShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return Button {
            onTranslateDraftOnly()
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "translate")
                    .font(.system(size: 10, weight: .semibold))
                Text(QuickReplyCrossLangL10n.string("quick_reply.ai.cta.translate_only", localeCode: localeCode))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.medium)
                    .lineLimit(1)
            }
            .foregroundStyle(palette.inkPrimary)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(pillShape.fill(palette.surfaceSubtle))
            .overlay(pillShape.strokeBorder(palette.borderStrong.opacity(0.65), lineWidth: 1))
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
        .focusEffectDisabled()
        .fixedSize()
        .help(QuickReplyCrossLangL10n.format(
            "quick_reply.ai.cta.translate_only_help",
            localeCode: localeCode,
            state.selectedTargetLanguage.nativeName
        ))
    }

    private var undoNoteButton: some View {
        let pillShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return Button {
            onRestoreOriginalNote()
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "arrow.uturn.backward")
                    .font(.system(size: 10, weight: .semibold))
                Text(QuickReplyCrossLangL10n.string("quick_reply.ai.cta.undo_note", localeCode: localeCode))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.medium)
                    .lineLimit(1)
            }
            .foregroundStyle(palette.inkSecondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(pillShape.fill(palette.surfaceSubtle))
            .overlay(pillShape.strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
        .focusEffectDisabled()
        .fixedSize()
        .help(QuickReplyCrossLangL10n.string("quick_reply.ai.cta.undo_note_help", localeCode: localeCode))
    }

    // MARK: - Quick Intent Chips & Error

    private var intentChipsRow: some View {
        PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 5) {
            ForEach(QuickReplyAiIntentPreset.allCases) { preset in
                QuickReplyAiIntentChipPill(
                    preset: preset,
                    localeCode: localeCode,
                    palette: palette,
                    reduceMotion: reduceMotion
                ) {
                    onTriggerIntentPreset(preset)
                }
            }
        }
    }

    private func errorBanner(_ message: String) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return HStack(spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 11))
                .foregroundStyle(palette.accentWarning)
            Text(message)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(2)
            Spacer(minLength: 4)
            PlumeIconButton(
                systemImage: "xmark",
                size: 18,
                iconSize: 9,
                helpText: QuickReplyCrossLangL10n.string("quick_reply.ai.back.collapse", localeCode: localeCode)
            ) {
                onDismissError()
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(shape.fill(palette.accentWarningSoft.opacity(0.85)))
        .overlay(shape.strokeBorder(palette.accentWarning.opacity(0.28), lineWidth: 1))
    }
}

private struct QuickReplyAiIntentChipPill: View {
    let preset: QuickReplyAiIntentPreset
    let localeCode: String
    let palette: PlumePalette
    let reduceMotion: Bool
    let action: () -> Void

    @State private var isHovering: Bool = false

    var body: some View {
        let shape = Capsule()
        Button(action: action) {
            HStack(spacing: 4.5) {
                Image(systemName: preset.sfSymbol)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(isHovering ? palette.accentAi : palette.accentAi.opacity(0.82))
                Text(preset.localizedLabel(localeCode: localeCode))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.medium)
                    .foregroundStyle(isHovering ? palette.inkPrimary : palette.inkSecondary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                shape.fill(isHovering ? palette.accentAiSoft : palette.surfaceSubtle)
            )
            .overlay(
                shape.strokeBorder(
                    isHovering ? palette.accentAi.opacity(0.36) : palette.borderSubtle,
                    lineWidth: 1
                )
            )
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
        .focusEffectDisabled()
        .onHover { hovering in
            withAnimation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion)) {
                isHovering = hovering
            }
        }
        .help(preset.localizedHelp(localeCode: localeCode))
    }
}
