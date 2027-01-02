import PlumeAppCore
import PlumeComposeKit
import PlumeModels
import SwiftUI

/// 310pt trailing Atelier drawer embedded inside `SignatureStudioSheetView`
/// for AI multilingual signature localization, cultural register tuning, Identity Fact Guard,
/// back-translation verification, and one-click profile persistence.
struct SignatureAiLocalizerDrawerView: View {
    @Bindable var store: AppStore
    let selectedProfile: SignatureProfile?
    @Binding var targetLanguage: TranslationTargetLanguage
    @Binding var register: SignatureAiRegister
    @Binding var outputFormat: SignatureAiOutputFormat
    @Binding var editedTitle: String
    @Binding var editedBody: String
    let result: SignatureAiLocalizationResult?
    let isRunning: Bool
    let errorMessage: String?
    let feedbackMessage: String?
    let canUndoLastApply: Bool
    let isDemoActive: Bool
    let localeCode: String

    let renderPreview: (String) -> String
    let onLocalize: (Bool) -> Void
    let onResyncMissingTokens: ([String]) -> Void
    let onSaveAsNewProfile: () -> Void
    let onApplyToCurrentProfile: () -> Void
    let onUndoLastApply: () -> Void
    let onOpenDisclaimerStudio: () -> Void
    let onOpenAiSettings: () -> Void

    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette

    private var isAiLive: Bool { store.settings.ai.enabled }
    private var glossaryCount: Int { TranslationGlossaryStore.shared.enabledEntries.count }

    private var liveFactGuard: SignatureAiFactGuardResult {
        guard let sourceBody = selectedProfile?.body else {
            return result?.factGuard ?? SignatureAiFactGuardResult()
        }
        return SignatureAiLocalizerEngine.verifyIdentityFactGuard(
            sourceBody: sourceBody,
            localizedBody: editedBody
        )
    }

    private func l(_ key: String) -> String {
        SignatureAiLocalizerL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        let localeId = localeCode.lowercased().hasPrefix("zh") ? "zh_Hans" : "en"
        return String(format: l(key), locale: Locale(identifier: localeId), arguments: args)
    }

    var body: some View {
        VStack(spacing: 0) {
            drawerHeader
            Rectangle().fill(palette.borderSubtle).frame(height: 1)

            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    if !isAiLive && !isDemoActive {
                        aiDisabledBanner
                    }

                    if let feedbackMessage, !feedbackMessage.isEmpty {
                        feedbackBanner(feedbackMessage)
                    }

                    if let errorMessage, !errorMessage.isEmpty {
                        errorBanner(errorMessage)
                    }

                    controlsCard

                    if let result {
                        resultPreviewSection(result)
                    } else {
                        emptyPromptCard
                    }

                    disclaimerLauncherButton
                }
                .padding(PlumeMetrics.space3)
            }
        }
        .background(palette.canvasList.opacity(0.75))
    }

    // MARK: - Header

    private var drawerHeader: some View {
        HStack(spacing: 8) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft)
                Image(systemName: "sparkles")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 26, height: 26)

            VStack(alignment: .leading, spacing: 1) {
                Text(l("sig_ai.drawer.title"))
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                Text(l("sig_ai.drawer.subtitle"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            if let result, result.fromCache {
                statusBadge(l("sig_ai.badge.cached"), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
            } else {
                statusBadge(
                    isAiLive ? l("sig_ai.badge.live") : (isDemoActive ? l("sig_ai.badge.demo") : l("sig_ai.badge.scaffold")),
                    fg: isAiLive ? palette.accentSuccess : palette.accentAi,
                    bg: isAiLive ? palette.accentSuccessSoft : palette.accentAiSoft
                )
            }
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, 10)
        .background(palette.canvasList)
    }

    // MARK: - Banners

    private var aiDisabledBanner: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "sparkles.rectangle.stack")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(palette.accentWarning)
                Text(l("sig_ai.disabled.title"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
            }
            Text(l("sig_ai.disabled.subtitle"))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Button(l("sig_ai.disabled.open_settings")) {
                onOpenAiSettings()
                openSettings()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(shape.fill(palette.accentWarningSoft.opacity(0.65)))
        .overlay(shape.strokeBorder(palette.accentWarning.opacity(0.32), lineWidth: 1))
    }

    private func feedbackBanner(_ message: String) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return HStack(spacing: 6) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(palette.accentSuccess)
            Text(message)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(shape.fill(palette.accentSuccessSoft.opacity(0.75)))
        .overlay(shape.strokeBorder(palette.accentSuccess.opacity(0.32), lineWidth: 1))
    }

    private func errorBanner(_ message: String) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return HStack(spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(palette.accentDanger)
            Text(message)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(shape.fill(palette.accentDangerSoft.opacity(0.75)))
        .overlay(shape.strokeBorder(palette.accentDanger.opacity(0.32), lineWidth: 1))
    }

    // MARK: - Controls Card

    private var controlsCard: some View {
        drawerCard {
            // Target Language + Glossary pill
            HStack(spacing: 6) {
                Text(l("sig_ai.lang.label"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)

                Menu {
                    ForEach(TranslationTargetLanguage.allCases) { lang in
                        Button("\(lang.sigAiShortCode) · \(lang.nativeName)") {
                            targetLanguage = lang
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(targetLanguage.sigAiShortCode)
                            .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(palette.accentAi)
                        Text(targetLanguage.nativeName)
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.inkPrimary)
                            .lineLimit(1)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 8))
                            .foregroundStyle(palette.inkTertiary)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1).fill(palette.surfaceSubtle))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1).strokeBorder(palette.borderSubtle, lineWidth: 1))
                }
                .menuStyle(.borderlessButton)
                .fixedSize()

                Spacer(minLength: 2)

                if glossaryCount > 0 {
                    statusBadge(
                        lf("sig_ai.badge.glossary_fmt", Int64(glossaryCount)),
                        fg: palette.accentPrimary,
                        bg: palette.accentPrimarySoft
                    )
                }
            }

            // Cultural Register 2x2 pill grid
            VStack(alignment: .leading, spacing: 5) {
                Text(l("sig_ai.register.label"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)

                LazyVGrid(
                    columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)],
                    spacing: 6
                ) {
                    ForEach(SignatureAiRegister.allCases) { candidate in
                        registerChip(candidate)
                    }
                }
            }

            // Output Format segmented control
            VStack(alignment: .leading, spacing: 4) {
                Text(l("sig_ai.format.label"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)

                Picker("", selection: $outputFormat) {
                    ForEach(SignatureAiOutputFormat.allCases) { fmt in
                        Text(fmt.localizedTitle(localeCode: localeCode)).tag(fmt)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .controlSize(.small)
            }

            // Generate & Regenerate row
            HStack(spacing: 6) {
                Button {
                    onLocalize(false)
                } label: {
                    HStack(spacing: 5) {
                        if isRunning {
                            ProgressView().controlSize(.mini)
                        } else {
                            Image(systemName: "wand.and.stars")
                                .font(.system(size: 11, weight: .semibold))
                        }
                        Text(isRunning ? l("sig_ai.action.localizing") : l("sig_ai.action.localize"))
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .disabled(isRunning || selectedProfile == nil)

                if result != nil {
                    Button {
                        onLocalize(true)
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 11, weight: .semibold))
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    .disabled(isRunning)
                    .help(l("sig_ai.action.regenerate"))
                }
            }
        }
    }

    private func registerChip(_ candidate: SignatureAiRegister) -> some View {
        let isSelected = register == candidate
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return Button {
            register = candidate
        } label: {
            HStack(spacing: 4) {
                Image(systemName: candidate.systemImage)
                    .font(.system(size: 10, weight: .semibold))
                Text(candidate.localizedTitle(localeCode: localeCode))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(isSelected ? .semibold : .medium)
                    .lineLimit(1)
            }
            .foregroundStyle(isSelected ? palette.accentAi : palette.inkPrimary)
            .padding(.horizontal, 7)
            .padding(.vertical, 5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(shape.fill(isSelected ? palette.accentAiSoft : palette.surfaceSubtle))
            .overlay(
                shape.strokeBorder(
                    isSelected ? palette.accentAi.opacity(0.45) : palette.borderSubtle,
                    lineWidth: 1
                )
            )
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
        .focusEffectDisabled()
        .help(candidate.localizedSubtitle(localeCode: localeCode))
    }

    // MARK: - Result Cards

    private func resultPreviewSection(_ result: SignatureAiLocalizationResult) -> some View {
        let guardResult = liveFactGuard
        let rendered = ComposeSignatureHelper.normalize(renderPreview(editedBody))

        return VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            // Fact Guard strip
            factGuardCard(guardResult)

            // Editable Title & Body + Actions
            drawerCard {
                VStack(alignment: .leading, spacing: 4) {
                    Text(l("sig_ai.result.title_label"))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)

                    TextField("", text: $editedTitle)
                        .textFieldStyle(.plain)
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1).fill(palette.surfaceSubtle))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1).strokeBorder(palette.borderSubtle, lineWidth: 1))
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(l("sig_ai.result.body_label"))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)

                    TextEditor(text: $editedBody)
                        .font(.system(size: 11.5, design: .monospaced))
                        .foregroundStyle(palette.inkPrimary)
                        .scrollContentBackground(.hidden)
                        .padding(5)
                        .frame(minHeight: 84, maxHeight: 112)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1).fill(palette.surfaceSubtle))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1).strokeBorder(palette.borderSubtle, lineWidth: 1))
                }

                if let rendered {
                    VStack(alignment: .leading, spacing: 4) {
                        Label(l("sig_ai.result.rendered_label"), systemImage: "eye")
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkSecondary)

                        Text("-- \n\(rendered)")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(palette.inkPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(8)
                            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1).fill(palette.surfaceCardElevated))
                            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1).strokeBorder(palette.borderSubtle, lineWidth: 1))
                    }
                }

                // Store persistence actions
                HStack(spacing: 6) {
                    Button {
                        onSaveAsNewProfile()
                    } label: {
                        Label(l("sig_ai.action.save_new"), systemImage: "plus.rectangle.on.rectangle")
                            .lineLimit(1)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))

                    Button {
                        onApplyToCurrentProfile()
                    } label: {
                        Text(l("sig_ai.action.apply_current"))
                            .lineLimit(1)
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    .disabled(selectedProfile == nil)
                }

                if canUndoLastApply {
                    Button {
                        onUndoLastApply()
                    } label: {
                        Label(l("sig_ai.action.undo_apply"), systemImage: "arrow.uturn.backward")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                }
            }

            // Back-Translation verification card
            if !result.backTranslationBody.isEmpty {
                drawerCard {
                    Label(l("sig_ai.result.back_translation"), systemImage: "arrow.left.arrow.right")
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkSecondary)

                    Text(result.backTranslationBody)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            // Cultural etiquette notes
            if !result.culturalNotes.isEmpty {
                drawerCard {
                    Label(l("sig_ai.result.cultural_notes"), systemImage: "globe.asia.australia")
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.accentAi)

                    ForEach(Array(result.culturalNotes.enumerated()), id: \.offset) { _, note in
                        HStack(alignment: .top, spacing: 6) {
                            Text("•")
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(palette.accentAi)
                            Text(note)
                                .plumeFont(PlumeTypography.timestamp)
                                .foregroundStyle(palette.inkSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
        }
    }

    private func factGuardCard(_ guardResult: SignatureAiFactGuardResult) -> some View {
        let ok = guardResult.isAllVerified
        let tint = ok ? palette.accentSuccess : palette.accentWarning
        let softBg = ok ? palette.accentSuccessSoft : palette.accentWarningSoft
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)

        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: ok ? "checkmark.shield.fill" : "exclamationmark.triangle.fill")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(tint)
                Text(l("sig_ai.guard.title"))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)

                Spacer(minLength: 4)

                if guardResult.totalCheckedCount == 0 {
                    statusBadge(l("sig_ai.guard.no_tokens"), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
                } else if ok {
                    statusBadge(
                        lf("sig_ai.guard.all_verified_fmt", Int64(guardResult.verifiedTokens.count), Int64(guardResult.totalCheckedCount)),
                        fg: palette.accentSuccess,
                        bg: palette.accentSuccessSoft
                    )
                } else {
                    statusBadge(
                        lf("sig_ai.guard.missing_fmt", Int64(guardResult.missingTokens.count)),
                        fg: palette.accentWarning,
                        bg: palette.accentWarningSoft
                    )
                }
            }

            if !guardResult.verifiedTokens.isEmpty || !guardResult.missingTokens.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 5) {
                        ForEach(guardResult.verifiedTokens, id: \.self) { token in
                            factPill(token, verified: true)
                        }
                        ForEach(guardResult.missingTokens, id: \.self) { token in
                            factPill(token, verified: false)
                        }
                    }
                }
            }

            if !guardResult.missingTokens.isEmpty {
                Button {
                    onResyncMissingTokens(guardResult.missingTokens)
                } label: {
                    Label(l("sig_ai.action.resync_tokens"), systemImage: "arrow.triangle.2.circlepath")
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }
        }
        .padding(9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(shape.fill(softBg.opacity(0.45)))
        .overlay(shape.strokeBorder(tint.opacity(0.32), lineWidth: 1))
    }

    private func factPill(_ token: String, verified: Bool) -> some View {
        let fg = verified ? palette.accentSuccess : palette.accentWarning
        let bg = verified ? palette.accentSuccessSoft : palette.accentWarningSoft
        return HStack(spacing: 3) {
            Image(systemName: verified ? "checkmark" : "exclamationmark")
                .font(.system(size: 8.5, weight: .bold))
            Text(token)
                .font(.system(size: 10, weight: .medium, design: .monospaced))
                .lineLimit(1)
        }
        .foregroundStyle(fg)
        .padding(.horizontal, 6)
        .padding(.vertical, 2.5)
        .background(Capsule().fill(bg))
    }

    private var emptyPromptCard: some View {
        drawerCard {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Image(systemName: "globe")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(palette.accentAi)
                    Text(l("sig_ai.empty.title"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                }
                Text(l("sig_ai.empty.subtitle"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var disclaimerLauncherButton: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
        return Button {
            onOpenDisclaimerStudio()
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "doc.text.magnifyingglass")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
                Text(l("sig_ai.action.open_disclaimer"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 4)
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(palette.inkTertiary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(shape.fill(palette.surfaceCard))
            .overlay(shape.strokeBorder(palette.accentAi.opacity(0.32), lineWidth: 1))
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.98))
        .focusEffectDisabled()
    }

    // MARK: - Helpers

    private func drawerCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            content()
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func statusBadge(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(fg)
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(Capsule().fill(bg))
            .lineLimit(1)
    }
}
