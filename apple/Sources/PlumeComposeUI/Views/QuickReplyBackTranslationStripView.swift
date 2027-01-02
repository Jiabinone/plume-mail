import PlumeAppCore
import PlumeComposeKit
import PlumeModels
import SwiftUI

/// Collapsible live back-translation & factual integrity strip shown above the quick-reply action bar.
package struct QuickReplyBackTranslationStripView: View {
    package let result: QuickReplyCrossLangResult?
    package let isBackTranslating: Bool
    package let backTranslationError: String?
    package let isCollapsed: Bool
    package let targetLanguage: TranslationTargetLanguage
    package let userNativeLanguage: TranslationTargetLanguage
    package let localeCode: String
    package let onToggleCollapse: () -> Void
    package let onRegenerateWithTone: (QuickReplyAiTone) -> Void
    package let onRestoreOriginalNote: () -> Void
    package let onRetryBackTranslation: () -> Void
    package let onHideStrip: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    package init(
        result: QuickReplyCrossLangResult?,
        isBackTranslating: Bool,
        backTranslationError: String?,
        isCollapsed: Bool,
        targetLanguage: TranslationTargetLanguage,
        userNativeLanguage: TranslationTargetLanguage,
        localeCode: String,
        onToggleCollapse: @escaping () -> Void,
        onRegenerateWithTone: @escaping (QuickReplyAiTone) -> Void,
        onRestoreOriginalNote: @escaping () -> Void,
        onRetryBackTranslation: @escaping () -> Void,
        onHideStrip: @escaping () -> Void
    ) {
        self.result = result
        self.isBackTranslating = isBackTranslating
        self.backTranslationError = backTranslationError
        self.isCollapsed = isCollapsed
        self.targetLanguage = targetLanguage
        self.userNativeLanguage = userNativeLanguage
        self.localeCode = localeCode
        self.onToggleCollapse = onToggleCollapse
        self.onRegenerateWithTone = onRegenerateWithTone
        self.onRestoreOriginalNote = onRestoreOriginalNote
        self.onRetryBackTranslation = onRetryBackTranslation
        self.onHideStrip = onHideStrip
    }

    private var activeTarget: TranslationTargetLanguage {
        result?.targetLanguage ?? targetLanguage
    }

    private var activeBackTarget: TranslationTargetLanguage {
        result?.backTranslationLanguage ?? userNativeLanguage
    }

    private var canRestoreNote: Bool {
        guard let snapshot = result?.originalNoteSnapshot else { return false }
        return !snapshot.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    package var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        VStack(alignment: .leading, spacing: 6) {
            headerRow

            if !isCollapsed {
                bodyContent
                    .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .background(shape.fill(palette.surfaceSubtle))
        .overlay(
            shape.strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.28 : 0.22), lineWidth: 1)
        )
    }

    // MARK: - Header Row

    private var headerRow: some View {
        HStack(spacing: 6) {
            Button {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    onToggleCollapse()
                }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: isCollapsed ? "chevron.right" : "chevron.down")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)

                    Image(systemName: "arrow.triangle.2.circlepath.circle.fill")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(palette.accentAi)

                    Text(QuickReplyCrossLangL10n.format(
                        "quick_reply.ai.back.title",
                        localeCode: localeCode,
                        activeTarget.nativeName,
                        activeBackTarget.nativeName
                    ))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()

            if result?.isDemo == true {
                Text(QuickReplyCrossLangL10n.string("quick_reply.ai.back.demo_badge", localeCode: localeCode))
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1.5)
                    .background(Capsule().fill(palette.accentAiSoft))
            }

            if let factCheck = result?.factCheck {
                factualIntegrityBadge(factCheck)
            }

            Spacer(minLength: 4)

            if result != nil {
                toneRegenerateMenu
            }

            if canRestoreNote {
                restoreNoteButton
            }

            PlumeIconButton(
                systemImage: "xmark",
                size: 18,
                iconSize: 9,
                helpText: QuickReplyCrossLangL10n.string("quick_reply.ai.back.collapse", localeCode: localeCode),
                accessibilityLabelText: QuickReplyCrossLangL10n.string("quick_reply.ai.back.collapse", localeCode: localeCode)
            ) {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    onHideStrip()
                }
            }
        }
    }

    private func factualIntegrityBadge(_ factCheck: QuickReplyFactCheckResult) -> some View {
        let ok = factCheck.isConsistent
        let label = ok
            ? QuickReplyCrossLangL10n.string("quick_reply.ai.back.facts_ok", localeCode: localeCode)
            : QuickReplyCrossLangL10n.format(
                "quick_reply.ai.back.facts_warn",
                localeCode: localeCode,
                Int64(factCheck.missingTokens.count)
            )
        let help = ok
            ? QuickReplyCrossLangL10n.string("quick_reply.ai.back.facts_ok_help", localeCode: localeCode)
            : QuickReplyCrossLangL10n.format(
                "quick_reply.ai.back.facts_warn_detail",
                localeCode: localeCode,
                factCheck.missingTokens.joined(separator: ", ")
            )

        return HStack(spacing: 3.5) {
            Image(systemName: ok ? "checkmark.shield.fill" : "exclamationmark.triangle.fill")
                .font(.system(size: 10, weight: .semibold))
            Text(label)
                .font(.system(size: 10.5, weight: .semibold))
                .lineLimit(1)
        }
        .foregroundStyle(ok ? palette.accentSuccess : palette.accentWarning)
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(Capsule().fill(ok ? palette.accentSuccessSoft : palette.accentWarningSoft))
        .help(help)
    }

    private var toneRegenerateMenu: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1)
        return Menu {
            Section(QuickReplyCrossLangL10n.string("quick_reply.ai.menu.tone_section", localeCode: localeCode)) {
                ForEach(QuickReplyAiTone.allCases) { tone in
                    Button {
                        onRegenerateWithTone(tone)
                    } label: {
                        if result?.tone == tone {
                            Label(tone.localizedTitle(localeCode: localeCode), systemImage: "checkmark")
                        } else {
                            Label(tone.localizedTitle(localeCode: localeCode), systemImage: tone.sfSymbol)
                        }
                    }
                }
            }
        } label: {
            HStack(spacing: 3.5) {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 9.5, weight: .semibold))
                Text(QuickReplyCrossLangL10n.string("quick_reply.ai.back.retry_tone", localeCode: localeCode))
                    .font(.system(size: 10.5, weight: .medium))
                    .lineLimit(1)
            }
            .foregroundStyle(palette.accentAi)
            .padding(.horizontal, 6.5)
            .padding(.vertical, 2.5)
            .background(shape.fill(palette.accentAiSoft))
            .overlay(shape.strokeBorder(palette.accentAi.opacity(0.25), lineWidth: 1))
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .focusEffectDisabled()
        .fixedSize()
        .help(QuickReplyCrossLangL10n.string("quick_reply.ai.back.retry_tone_help", localeCode: localeCode))
    }

    private var restoreNoteButton: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1)
        return Button {
            onRestoreOriginalNote()
        } label: {
            HStack(spacing: 3.5) {
                Image(systemName: "arrow.uturn.backward")
                    .font(.system(size: 9.5, weight: .semibold))
                Text(QuickReplyCrossLangL10n.string("quick_reply.ai.cta.undo_note", localeCode: localeCode))
                    .font(.system(size: 10.5, weight: .medium))
                    .lineLimit(1)
            }
            .foregroundStyle(palette.inkSecondary)
            .padding(.horizontal, 6.5)
            .padding(.vertical, 2.5)
            .background(shape.fill(palette.surfaceCard))
            .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
        .focusEffectDisabled()
        .fixedSize()
        .help(QuickReplyCrossLangL10n.string("quick_reply.ai.cta.undo_note_help", localeCode: localeCode))
    }

    // MARK: - Body Content

    @ViewBuilder
    private var bodyContent: some View {
        if isBackTranslating {
            HStack(spacing: 6) {
                ProgressView()
                    .controlSize(.mini)
                Text(QuickReplyCrossLangL10n.format(
                    "quick_reply.ai.back.loading",
                    localeCode: localeCode,
                    activeBackTarget.nativeName
                ))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                Spacer(minLength: 0)
            }
            .padding(.vertical, 2)
        } else if let backError = backTranslationError, !backError.isEmpty {
            HStack(spacing: 6) {
                Image(systemName: "exclamationmark.circle.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(palette.accentWarning)
                Text(backError)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(2)
                Spacer(minLength: 4)
                Button {
                    onRetryBackTranslation()
                } label: {
                    Text(QuickReplyCrossLangL10n.string("quick_reply.ai.back.retry", localeCode: localeCode))
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(palette.accentAi)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .background(Capsule().fill(palette.accentAiSoft))
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                .focusEffectDisabled()
            }
        } else if let backBody = result?.backTranslatedBody,
                  !backBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                ScrollView {
                    Text(backBody)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: 74)

                if let factCheck = result?.factCheck, !factCheck.isConsistent {
                    HStack(spacing: 5) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(palette.accentWarning)
                        Text(QuickReplyCrossLangL10n.format(
                            "quick_reply.ai.back.facts_warn_detail",
                            localeCode: localeCode,
                            factCheck.missingTokens.joined(separator: " · ")
                        ))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(2)
                    }
                    .padding(.top, 2)
                }
            }
        } else if let result, result.targetLanguage == activeBackTarget {
            Text(QuickReplyCrossLangL10n.format(
                "quick_reply.ai.back.same_language_hint",
                localeCode: localeCode,
                activeBackTarget.nativeName
            ))
            .plumeFont(PlumeTypography.timestamp)
            .foregroundStyle(palette.inkTertiary)
            .lineLimit(1)
        }
    }
}
