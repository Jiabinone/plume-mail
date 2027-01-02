import PlumeAppCore
import PlumeModels
import PlumeTriageKit
import SwiftUI

/// Compact inline cross-language Quick Reply studio inside the Menu Bar popover.
package struct MenuBarAiQuickReplyPopoverView: View {
    package let message: MessageSummary
    package let senderLanguageTag: String
    package let draft: MenuBarAiQuickReplyDraft?
    package let isGenerating: Bool
    package let errorMessage: String?
    package let isAiEnabled: Bool
    package let isDemoMode: Bool
    package let localeCode: String

    @Binding package var intent: String
    @Binding package var tone: MenuBarAiReplyTone
    @Binding package var editedSubject: String
    @Binding package var editedBody: String

    package let onGenerate: () -> Void
    package let onCopy: () -> Void
    package let onOpenInCompose: () -> Void
    package let onClose: () -> Void
    package let onOpenAiSettings: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isBackTranslationExpanded: Bool = true
    @State private var isCopied: Bool = false
    @State private var closeHovered: Bool = false

    package init(
        message: MessageSummary,
        senderLanguageTag: String,
        draft: MenuBarAiQuickReplyDraft?,
        isGenerating: Bool,
        errorMessage: String?,
        isAiEnabled: Bool,
        isDemoMode: Bool,
        localeCode: String,
        intent: Binding<String>,
        tone: Binding<MenuBarAiReplyTone>,
        editedSubject: Binding<String>,
        editedBody: Binding<String>,
        onGenerate: @escaping () -> Void,
        onCopy: @escaping () -> Void,
        onOpenInCompose: @escaping () -> Void,
        onClose: @escaping () -> Void,
        onOpenAiSettings: @escaping () -> Void
    ) {
        self.message = message
        self.senderLanguageTag = senderLanguageTag
        self.draft = draft
        self.isGenerating = isGenerating
        self.errorMessage = errorMessage
        self.isAiEnabled = isAiEnabled
        self.isDemoMode = isDemoMode
        self.localeCode = localeCode
        self._intent = intent
        self._tone = tone
        self._editedSubject = editedSubject
        self._editedBody = editedBody
        self.onGenerate = onGenerate
        self.onCopy = onCopy
        self.onOpenInCompose = onOpenInCompose
        self.onClose = onClose
        self.onOpenAiSettings = onOpenAiSettings
    }

    private func lc(_ key: String) -> String {
        MenuBarAiL10n.string(key, localeCode: localeCode)
    }

    private func lcf(_ key: String, _ args: CVarArg...) -> String {
        let resolved = MenuBarAiL10n.resolvedLocaleCode(from: localeCode)
        return String(format: lc(key), locale: Locale(identifier: resolved), arguments: args)
    }

    private var senderLanguageLabel: String {
        MenuBarAiEngine.languageLabel(forTag: senderLanguageTag, localeCode: localeCode)
    }

    private var hasDraftContent: Bool {
        !editedBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    package var body: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 10, leading: 11, bottom: 10, trailing: 11),
            elevation: .floating,
            tint: palette.accentAi
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                headerRow
                targetContextCard
                toneSelectorRow
                intentInputRow

                if let errorMessage, !errorMessage.isEmpty {
                    errorBanner(errorMessage)
                }

                if isGenerating && !hasDraftContent {
                    generatingIndicator
                } else if hasDraftContent || draft != nil {
                    draftEditorSection
                }

                if let draft,
                   let backTranslation = draft.backTranslation,
                   !backTranslation.isEmpty {
                    backTranslationCard(
                        text: backTranslation,
                        backTag: draft.backTranslationLanguageTag
                    )
                }

                if !isAiEnabled && !isDemoMode {
                    offlineHintRow
                }

                actionFooter
            }
        }
    }

    private var headerRow: some View {
        HStack(spacing: 6) {
            Image(systemName: "sparkles")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(palette.accentAi)

            Text(lc("menubar.ai.reply.title"))
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)

            Spacer(minLength: 4)

            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(closeHovered ? palette.inkPrimary : palette.inkTertiary)
                    .frame(width: 20, height: 20)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1)
                            .fill(closeHovered ? palette.surfaceHover : Color.clear)
                    )
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.94))
            .focusEffectDisabled()
            .onHover { closeHovered = $0 }
            .help(lc("menubar.ai.reply.close_help"))
        }
    }

    private var targetContextCard: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Text(message.from.displayLabel)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)

                Spacer(minLength: 4)

                Text(lcf("menubar.ai.reply.matched_lang", senderLanguageLabel))
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(palette.accentAiSoft))
            }

            Text(message.subject.isEmpty ? L10n.string("common.no_subject", localeCode: localeCode) : message.subject)
                .font(.system(size: 11))
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(1)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(shape.fill(palette.surfaceSubtle))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private var toneSelectorRow: some View {
        HStack(spacing: 4) {
            ForEach(MenuBarAiReplyTone.allCases) { item in
                let isSelected = tone == item
                let pill = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        tone = item
                    }
                    onGenerate()
                } label: {
                    Text(item.localizedTitle(localeCode: localeCode))
                        .font(.system(size: 11, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(isSelected ? palette.accentAi : palette.inkSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4)
                        .background(
                            pill.fill(isSelected ? palette.accentAiSoft : palette.surfaceSubtle)
                        )
                        .overlay(
                            pill.strokeBorder(
                                isSelected ? palette.accentAi.opacity(0.32) : palette.borderSubtle,
                                lineWidth: 1
                            )
                        )
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
                .focusEffectDisabled()
            }
        }
    }

    private var intentInputRow: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(lc("menubar.ai.reply.intent_label"))
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(palette.inkTertiary)

            HStack(spacing: 6) {
                TextField(lc("menubar.ai.reply.intent_placeholder"), text: $intent)
                    .textFieldStyle(.plain)
                    .font(.system(size: 11.5))
                    .foregroundStyle(palette.inkPrimary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5.5)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(palette.surfaceCardElevated)
                    )
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .strokeBorder(palette.borderSubtle, lineWidth: 1)
                    )
                    .onSubmit {
                        onGenerate()
                    }

                PlumeSubtlePillButton(
                    title: hasDraftContent ? lc("menubar.ai.reply.regenerate") : lc("menubar.ai.reply.generate"),
                    systemImage: "sparkles",
                    prominentTint: palette.accentAi,
                    horizontalPadding: 9,
                    isLoading: isGenerating,
                    isDisabled: isGenerating
                ) {
                    onGenerate()
                }
            }
        }
    }

    private var generatingIndicator: some View {
        HStack(spacing: 6) {
            ProgressView()
                .controlSize(.mini)
                .scaleEffect(0.75)
            Text(lcf("menubar.ai.reply.generating", senderLanguageLabel))
                .font(.system(size: 11))
                .foregroundStyle(palette.inkSecondary)
        }
        .padding(.vertical, 8)
    }

    private var draftEditorSection: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 4) {
                Text(lcf("menubar.ai.reply.draft_label", senderLanguageLabel))
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(palette.inkSecondary)

                Spacer()

                if isGenerating {
                    ProgressView()
                        .controlSize(.mini)
                        .scaleEffect(0.65)
                }
            }

            HStack(spacing: 4) {
                Text(lc("menubar.ai.reply.subject_prefix"))
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(palette.inkTertiary)
                TextField("", text: $editedSubject)
                    .textFieldStyle(.plain)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(palette.inkPrimary)
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 4.5)
            .background(shape.fill(palette.surfaceCardElevated))
            .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))

            TextEditor(text: $editedBody)
                .font(.system(size: 11.5))
                .foregroundStyle(palette.inkPrimary)
                .scrollContentBackground(.hidden)
                .padding(5)
                .frame(height: 88)
                .background(shape.fill(palette.surfaceCardElevated))
                .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
    }

    private func backTranslationCard(text: String, backTag: String?) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        let routeLabel = backTag.map { "\(senderLanguageTag)→\($0)" } ?? senderLanguageTag

        return VStack(alignment: .leading, spacing: 4) {
            Button {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    isBackTranslationExpanded.toggle()
                }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "checkmark.shield.fill")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(palette.accentSuccess)

                    Text(lc("menubar.ai.reply.back_translation"))
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(palette.inkPrimary)

                    Text(routeLabel)
                        .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(palette.accentSuccess)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(palette.accentSuccessSoft))

                    Spacer()

                    Image(systemName: isBackTranslationExpanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if isBackTranslationExpanded {
                Text(text)
                    .font(.system(size: 11))
                    .foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineLimit(5)
                    .padding(.top, 1)
            }
        }
        .padding(7)
        .background(shape.fill(palette.accentSuccessSoft.opacity(palette.isDark ? 0.35 : 0.45)))
        .overlay(shape.strokeBorder(palette.accentSuccess.opacity(0.24), lineWidth: 1))
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 10))
                .foregroundStyle(palette.accentWarning)
            Text(lcf("menubar.ai.reply.error_prefix", message))
                .font(.system(size: 10.5))
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(2)
        }
    }

    private var offlineHintRow: some View {
        HStack(spacing: 6) {
            Text(lc("menubar.ai.reply.offline_badge"))
                .font(.system(size: 10))
                .foregroundStyle(palette.inkTertiary)
                .lineLimit(1)
            Spacer(minLength: 2)
            Button(lc("menubar.ai.digest.open_settings"), action: onOpenAiSettings)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(palette.accentAi)
                .buttonStyle(.plain)
        }
    }

    private var actionFooter: some View {
        HStack(spacing: PlumeMetrics.space2) {
            PlumeSubtlePillButton(
                title: isCopied ? lc("menubar.ai.reply.copied") : lc("menubar.ai.reply.copy"),
                systemImage: isCopied ? "checkmark" : "doc.on.doc",
                horizontalPadding: 9,
                isDisabled: !hasDraftContent
            ) {
                onCopy()
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    isCopied = true
                }
                Task {
                    try? await Task.sleep(nanoseconds: 1_500_000_000)
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        isCopied = false
                    }
                }
            }

            Spacer(minLength: 4)

            PlumeSubtlePillButton(
                title: lc("menubar.ai.reply.open_compose"),
                systemImage: "square.and.pencil",
                prominentTint: palette.accentPrimary,
                horizontalPadding: 11,
                isDisabled: !hasDraftContent
            ) {
                onOpenInCompose()
            }
        }
        .padding(.top, 2)
    }
}
