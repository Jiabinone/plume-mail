import PlumeAppCore
import PlumeModels
import PlumeTriageKit
import SwiftUI

/// Inline Atelier studio card rendered inside `CommandPaletteView` (`⌘K`) when `.aiTranslate`
/// (`tr:` / `tr->ja` / `翻译:`) mode is active.
package struct CommandPaletteAiTranslatorCardView: View {
    package let inputText: String
    package let selectedTargetLanguage: TranslationTargetLanguage
    package let selectedTone: CommandPaletteAiTone
    package let result: CommandPaletteAiTranslationResult?
    package let selectedEmailSubject: String?
    package let isTranslating: Bool
    package let isBackTranslating: Bool
    package let isDemoActive: Bool
    package let isAiEnabled: Bool
    package let errorMessage: String?
    package let localeCode: String

    package let onSelectTarget: (TranslationTargetLanguage) -> Void
    package let onSelectTone: (CommandPaletteAiTone) -> Void
    package let onTranslateSelectedEmail: () -> Void
    package let onSelectSample: (CommandPaletteAiStarterSample) -> Void
    package let onRefresh: () -> Void
    package let onVerifyBackTranslation: () -> Void
    package let onCopyTranslation: (String) -> Void
    package let onCopyBilingual: (CommandPaletteAiTranslationResult) -> Void
    package let onSwapLanguages: (CommandPaletteAiTranslationResult) -> Void
    package let onSendToCompose: (CommandPaletteAiTranslationResult) -> Void
    package let onOpenAiSettings: () -> Void

    @Environment(\.plumePalette) private var palette
    @State private var showCopiedFeedback: Bool = false

    package init(
        inputText: String,
        selectedTargetLanguage: TranslationTargetLanguage,
        selectedTone: CommandPaletteAiTone,
        result: CommandPaletteAiTranslationResult?,
        selectedEmailSubject: String?,
        isTranslating: Bool,
        isBackTranslating: Bool,
        isDemoActive: Bool,
        isAiEnabled: Bool,
        errorMessage: String?,
        localeCode: String,
        onSelectTarget: @escaping (TranslationTargetLanguage) -> Void,
        onSelectTone: @escaping (CommandPaletteAiTone) -> Void,
        onTranslateSelectedEmail: @escaping () -> Void,
        onSelectSample: @escaping (CommandPaletteAiStarterSample) -> Void,
        onRefresh: @escaping () -> Void,
        onVerifyBackTranslation: @escaping () -> Void,
        onCopyTranslation: @escaping (String) -> Void,
        onCopyBilingual: @escaping (CommandPaletteAiTranslationResult) -> Void,
        onSwapLanguages: @escaping (CommandPaletteAiTranslationResult) -> Void,
        onSendToCompose: @escaping (CommandPaletteAiTranslationResult) -> Void,
        onOpenAiSettings: @escaping () -> Void
    ) {
        self.inputText = inputText
        self.selectedTargetLanguage = selectedTargetLanguage
        self.selectedTone = selectedTone
        self.result = result
        self.selectedEmailSubject = selectedEmailSubject
        self.isTranslating = isTranslating
        self.isBackTranslating = isBackTranslating
        self.isDemoActive = isDemoActive
        self.isAiEnabled = isAiEnabled
        self.errorMessage = errorMessage
        self.localeCode = localeCode
        self.onSelectTarget = onSelectTarget
        self.onSelectTone = onSelectTone
        self.onTranslateSelectedEmail = onTranslateSelectedEmail
        self.onSelectSample = onSelectSample
        self.onRefresh = onRefresh
        self.onVerifyBackTranslation = onVerifyBackTranslation
        self.onCopyTranslation = onCopyTranslation
        self.onCopyBilingual = onCopyBilingual
        self.onSwapLanguages = onSwapLanguages
        self.onSendToCompose = onSendToCompose
        self.onOpenAiSettings = onOpenAiSettings
    }

    private var trimmedInput: String { inputText.trimmingCharacters(in: .whitespacesAndNewlines) }

    package var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                headerRow
                targetLanguageRow
                toneRow
                if !isAiEnabled && !isDemoActive { aiDisabledRow }
                if let errorMessage, !errorMessage.isEmpty { errorBanner(errorMessage) }
                if trimmedInput.isEmpty { quickStartPanel } else { translationOutputPanel }
            }
            .padding(PlumeMetrics.space3)
        }
        .frame(maxHeight: 360)
        .background(palette.surfaceSubtle.opacity(0.25))
    }

    // MARK: - Header & Controls

    private var headerRow: some View {
        HStack(spacing: 6) {
            Image(systemName: "sparkles")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.accentAi)
            VStack(alignment: .leading, spacing: 0) {
                Text(l("palette_tr.title"))
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                Text(l("palette_tr.subtitle"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
            }
            Spacer(minLength: 4)
            statusBadge
            if result?.fromCache == true {
                pillBadge(text: l("palette_tr.badge.cached"), fg: palette.inkSecondary, bg: palette.surfaceCard)
            }
            if !trimmedInput.isEmpty {
                PlumeIconButton(
                    systemImage: "arrow.clockwise",
                    isDisabled: isTranslating,
                    size: 24,
                    iconSize: 11,
                    helpText: l("palette_tr.action.refresh")
                ) { onRefresh() }
                    .focusEffectDisabled()
            }
        }
    }

    private var statusBadge: some View {
        let (key, fg, bg): (String, Color, Color) = if isTranslating {
            ("palette_tr.badge.translating", palette.accentAi, palette.accentAiSoft)
        } else if result?.usedLiveAi == true || (isAiEnabled && !isDemoActive) {
            ("palette_tr.badge.live", palette.accentAi, palette.surfaceCard)
        } else if isDemoActive {
            ("palette_tr.badge.demo", palette.accentWarning, palette.accentWarningSoft)
        } else {
            ("palette_tr.badge.local", palette.inkSecondary, palette.surfaceCard)
        }
        return pillBadge(text: l(key), fg: fg, bg: bg)
    }

    private var targetLanguageRow: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(l("palette_tr.section.target"))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)
            PlumeFlowLayout(horizontalSpacing: 5, verticalSpacing: 5) {
                ForEach(TranslationTargetLanguage.allCases) { lang in
                    selectablePill(
                        title: lang.nativeName,
                        icon: nil,
                        isSelected: lang == selectedTargetLanguage,
                        accent: palette.accentPrimary,
                        accentSoft: palette.accentPrimarySoft
                    ) { onSelectTarget(lang) }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var toneRow: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(l("palette_tr.section.tone"))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)
            PlumeFlowLayout(horizontalSpacing: 5, verticalSpacing: 5) {
                ForEach(CommandPaletteAiTone.allCases) { tone in
                    selectablePill(
                        title: tone.localizedTitle(localeCode: localeCode),
                        icon: tone.systemImage,
                        isSelected: tone == selectedTone,
                        accent: palette.accentAi,
                        accentSoft: palette.accentAiSoft
                    ) { onSelectTone(tone) }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func selectablePill(
        title: String,
        icon: String?,
        isSelected: Bool,
        accent: Color,
        accentSoft: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if let icon {
                    Image(systemName: icon).font(.system(size: 9.5, weight: .semibold))
                }
                Text(title)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(isSelected ? .semibold : .medium)
            }
            .foregroundStyle(isSelected ? accent : palette.inkSecondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 3.5)
            .background(Capsule().fill(isSelected ? accentSoft : palette.surfaceCard))
            .overlay(
                Capsule().strokeBorder(
                    isSelected ? accent.opacity(palette.isDark ? 0.40 : 0.28) : palette.borderSubtle,
                    lineWidth: 0.75
                )
            )
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97, pressedOpacity: 0.9))
        .focusEffectDisabled()
    }

    // MARK: - Quick Start (Empty Input)

    private var quickStartPanel: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return VStack(alignment: .leading, spacing: 8) {
            Text(l("palette_tr.empty.prompt"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)

            if let selectedEmailSubject, !selectedEmailSubject.isEmpty {
                Button { onTranslateSelectedEmail() } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "envelope")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(palette.accentPrimary)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(l("palette_tr.quick.selected_email"))
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(.semibold)
                                .foregroundStyle(palette.inkPrimary)
                            Text(selectedEmailSubject)
                                .plumeFont(PlumeTypography.timestamp)
                                .foregroundStyle(palette.inkSecondary)
                                .lineLimit(1)
                                .truncationMode(.tail)
                        }
                        Spacer(minLength: 4)
                        Image(systemName: "sparkles")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(palette.accentAi)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .strokeBorder(palette.accentPrimary.opacity(0.28), lineWidth: 0.9)
                    )
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.985, pressedOpacity: 0.92))
                .focusEffectDisabled()
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(l("palette_tr.quick.examples"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                    ForEach(CommandPaletteAiStarterSample.defaults) { sample in
                        Button { onSelectSample(sample) } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "globe")
                                    .font(.system(size: 9.5, weight: .semibold))
                                    .foregroundStyle(palette.accentAi)
                                Text(sample.text)
                                    .plumeFont(PlumeTypography.timestamp)
                                    .foregroundStyle(palette.inkPrimary)
                                    .lineLimit(1)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(palette.surfaceCard))
                            .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 0.75))
                        }
                        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97, pressedOpacity: 0.9))
                        .focusEffectDisabled()
                    }
                }
            }

            Text(l("palette_tr.quick.hint"))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(shape.fill(palette.surfaceCard.opacity(0.7)))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 0.75))
    }

    // MARK: - Output Panel

    @ViewBuilder
    private var translationOutputPanel: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        if isTranslating && result == nil {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text(l("palette_tr.badge.translating"))
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkSecondary)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(shape.fill(palette.surfaceCard))
            .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 0.85))
        } else if let result {
            VStack(alignment: .leading, spacing: 8) {
                outputMetaRow(result)
                Text(result.translatedText)
                    .plumeFont(PlumeTypography.body)
                    .foregroundStyle(palette.inkPrimary)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if !result.matchedGlossaryTerms.isEmpty {
                    glossaryLockedRow(result.matchedGlossaryTerms)
                }
                backTranslationStrip(result)
                Divider().overlay(palette.borderSubtle)
                actionFooter(result)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(shape.fill(palette.surfaceCard))
            .overlay(shape.strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.35 : 0.22), lineWidth: 0.9))
        }
    }

    private func outputMetaRow(_ result: CommandPaletteAiTranslationResult) -> some View {
        HStack(spacing: 6) {
            Text(CommandPaletteAiTranslatorL10n.format("palette_tr.detected_fmt", localeCode: localeCode, result.detectedSourceLanguage.nativeName))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)
            Text("→ \(result.targetLanguage.nativeName)")
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .foregroundStyle(palette.accentPrimary)
            Spacer(minLength: 4)
            if result.missingFactTokens.isEmpty {
                HStack(spacing: 3.5) {
                    Image(systemName: "checkmark.shield").font(.system(size: 10, weight: .semibold))
                    Text(l("palette_tr.fact.verified")).plumeFont(PlumeTypography.timestamp).fontWeight(.medium)
                }
                .foregroundStyle(palette.accentSuccess)
                .padding(.horizontal, 6.5)
                .padding(.vertical, 2)
                .background(Capsule().fill(palette.accentSuccessSoft))
            } else {
                HStack(spacing: 3.5) {
                    Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 9.5, weight: .semibold))
                    Text(
                        CommandPaletteAiTranslatorL10n.format(
                            "palette_tr.fact.missing_fmt",
                            localeCode: localeCode,
                            result.missingFactTokens.joined(separator: ", ")
                        )
                    )
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.medium)
                    .lineLimit(1)
                }
                .foregroundStyle(palette.accentWarning)
                .padding(.horizontal, 6.5)
                .padding(.vertical, 2)
                .background(Capsule().fill(palette.accentWarningSoft))
            }
        }
    }

    private func glossaryLockedRow(_ terms: [String]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Image(systemName: "lock.fill")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
                Text(CommandPaletteAiTranslatorL10n.format("palette_tr.glossary.locked_fmt", localeCode: localeCode, Int64(terms.count)))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
            }
            PlumeFlowLayout(horizontalSpacing: 4, verticalSpacing: 4) {
                ForEach(terms, id: \.self) { term in
                    Text(term)
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.accentAi)
                        .padding(.horizontal, 6.5)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(palette.accentAiSoft))
                }
            }
        }
    }

    @ViewBuilder
    private func backTranslationStrip(_ result: CommandPaletteAiTranslationResult) -> some View {
        if let backText = result.backTranslation, !backText.isEmpty {
            VStack(alignment: .leading, spacing: 2) {
                Text(l("palette_tr.back_tr.title"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                Text(backText)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
        } else {
            Button { onVerifyBackTranslation() } label: {
                HStack(spacing: 5) {
                    if isBackTranslating {
                        ProgressView().controlSize(.mini)
                    } else {
                        Image(systemName: "arrow.triangle.2.circlepath").font(.system(size: 10, weight: .semibold))
                    }
                    Text(l(isBackTranslating ? "palette_tr.back_tr.verifying" : "palette_tr.back_tr.verify"))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.medium)
                }
                .foregroundStyle(palette.inkSecondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 3.5)
                .background(Capsule().fill(palette.surfaceSubtle))
                .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 0.75))
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97, pressedOpacity: 0.9))
            .focusEffectDisabled()
            .disabled(isBackTranslating)
        }
    }

    private func actionFooter(_ result: CommandPaletteAiTranslationResult) -> some View {
        HStack(spacing: 6) {
            footerChip(
                title: l(showCopiedFeedback ? "palette_tr.action.copied" : "palette_tr.action.copy"),
                icon: showCopiedFeedback ? "checkmark" : "doc.on.doc",
                fg: showCopiedFeedback ? palette.accentSuccess : palette.inkPrimary,
                bg: showCopiedFeedback ? palette.accentSuccessSoft : palette.surfaceSubtle
            ) {
                onCopyTranslation(result.translatedText)
                triggerCopiedFeedback()
            }
            footerChip(
                title: l("palette_tr.action.copy_bilingual"),
                icon: nil,
                fg: palette.inkSecondary,
                bg: palette.surfaceSubtle
            ) { onCopyBilingual(result) }
            footerChip(
                title: l("palette_tr.action.swap"),
                icon: "arrow.left.arrow.right",
                fg: palette.inkSecondary,
                bg: palette.surfaceSubtle
            ) { onSwapLanguages(result) }
            Spacer(minLength: 4)
            Button { onSendToCompose(result) } label: {
                HStack(spacing: 4) {
                    Image(systemName: "square.and.pencil").font(.system(size: 10, weight: .semibold))
                    Text(l("palette_tr.action.send_compose")).plumeFont(PlumeTypography.caption).fontWeight(.semibold)
                }
                .foregroundStyle(palette.inkOnAccent)
                .padding(.horizontal, 9)
                .padding(.vertical, 4.5)
                .background(Capsule().fill(palette.accentPrimary))
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
        }
    }

    private func footerChip(
        title: String,
        icon: String?,
        fg: Color,
        bg: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 3.5) {
                if let icon {
                    Image(systemName: icon).font(.system(size: 9.5, weight: .semibold))
                }
                Text(title).plumeFont(PlumeTypography.caption).fontWeight(.medium)
            }
            .foregroundStyle(fg)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Capsule().fill(bg))
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
    }

    // MARK: - Helpers

    private var aiDisabledRow: some View {
        HStack(spacing: 6) {
            Image(systemName: "info.circle")
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(palette.accentWarning)
            Text(l("palette_tr.ai_disabled.hint"))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            Button { onOpenAiSettings() } label: {
                Text(l("palette_tr.ai_disabled.open_settings"))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkOnAccent)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(palette.accentPrimary))
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 0.75))
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(palette.accentWarning)
            Text(message)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentWarningSoft))
    }

    private func pillBadge(text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .plumeFont(PlumeTypography.timestamp)
            .fontWeight(.medium)
            .foregroundStyle(fg)
            .padding(.horizontal, 6.5)
            .padding(.vertical, 2)
            .background(Capsule().fill(bg))
            .overlay(Capsule().strokeBorder(fg.opacity(0.24), lineWidth: 0.75))
    }

    private func l(_ key: String) -> String {
        CommandPaletteAiTranslatorL10n.string(key, localeCode: localeCode)
    }

    private func triggerCopiedFeedback() {
        showCopiedFeedback = true
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(1600))
            showCopiedFeedback = false
        }
    }
}
