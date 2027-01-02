import PlumeAppCore
import PlumeModels
import PlumeProductivityKit
import SwiftUI

/// Dedicated 760×580 Multilingual Cadence & Back-Translation Studio sheet:
/// 7-language target selector, tone control, Token Shield & Fact Guard bar,
/// editable localized copy alongside mother-tongue back-translation, and 3 delivery actions.
struct RecurringAiMultilingualSheetView: View {
    let sourceSchedule: RecurringSchedule
    @Binding var variant: RecurringAiLocalizedVariant?
    @Binding var targetLanguage: TranslationTargetLanguage
    @Binding var tone: RecurringAiTone
    let isGenerating: Bool
    let isSavingClone: Bool
    let errorMessage: String?
    let isAiEnabled: Bool
    let isDemoActive: Bool
    let glossaryCount: Int
    let localeCode: String
    let onOptionChanged: () -> Void
    let onRegenerate: () -> Void
    let onCopyLocalized: (RecurringAiLocalizedVariant) -> Void
    let onApplyCurrent: (RecurringAiLocalizedVariant) -> Void
    let onStackBilingual: (RecurringAiLocalizedVariant) -> Void
    let onSaveClone: (RecurringAiLocalizedVariant) -> Void
    let onReinsertMissingTokens: () -> Void
    let onOpenAiSettings: () -> Void

    init(
        sourceSchedule: RecurringSchedule,
        variant: Binding<RecurringAiLocalizedVariant?>,
        targetLanguage: Binding<TranslationTargetLanguage>,
        tone: Binding<RecurringAiTone>,
        isGenerating: Bool,
        isSavingClone: Bool,
        errorMessage: String?,
        isAiEnabled: Bool,
        isDemoActive: Bool,
        glossaryCount: Int,
        localeCode: String,
        onOptionChanged: (() -> Void)? = nil,
        onRegenerate: @escaping () -> Void,
        onCopyLocalized: @escaping (RecurringAiLocalizedVariant) -> Void,
        onApplyCurrent: @escaping (RecurringAiLocalizedVariant) -> Void,
        onStackBilingual: @escaping (RecurringAiLocalizedVariant) -> Void,
        onSaveClone: @escaping (RecurringAiLocalizedVariant) -> Void,
        onReinsertMissingTokens: @escaping () -> Void,
        onOpenAiSettings: @escaping () -> Void
    ) {
        self.sourceSchedule = sourceSchedule
        self._variant = variant
        self._targetLanguage = targetLanguage
        self._tone = tone
        self.isGenerating = isGenerating
        self.isSavingClone = isSavingClone
        self.errorMessage = errorMessage
        self.isAiEnabled = isAiEnabled
        self.isDemoActive = isDemoActive
        self.glossaryCount = glossaryCount
        self.localeCode = localeCode
        self.onOptionChanged = onOptionChanged ?? onRegenerate
        self.onRegenerate = onRegenerate
        self.onCopyLocalized = onCopyLocalized
        self.onApplyCurrent = onApplyCurrent
        self.onStackBilingual = onStackBilingual
        self.onSaveClone = onSaveClone
        self.onReinsertMissingTokens = onReinsertMissingTokens
        self.onOpenAiSettings = onOpenAiSettings
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.plumePalette) private var palette

    private var nativeLanguage: TranslationTargetLanguage {
        TranslationTargetLanguage.from(code: localeCode)
    }

    private func s(_ key: String) -> String {
        RecurringAiStrategistL10n.string(key, localeCode: localeCode)
    }

    private func sf(_ key: String, _ args: CVarArg...) -> String {
        String(
            format: RecurringAiStrategistL10n.string(key, localeCode: localeCode),
            locale: Locale(identifier: localeCode),
            arguments: args
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)
            sourceContextStrip
            Divider().overlay(palette.borderSubtle)
            controlsBar
            Divider().overlay(palette.borderSubtle)
            mainContent
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider().overlay(palette.borderSubtle)
            footerBar
        }
        .frame(width: 760, height: 580)
        .background(palette.canvasDetail)
        .onChange(of: targetLanguage) { _, _ in
            onOptionChanged()
        }
        .onChange(of: tone) { _, _ in
            onOptionChanged()
        }
    }

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "globe")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 1.5) {
                Text(s("rec_ai.ml.title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                Text(s("rec_ai.ml.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            Button { dismiss() } label: {
                Text(s("rec_ai.ml.close"))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
    }

    private var sourceContextStrip: some View {
        let sourceTokens = RecurringAiStrategistEngine.extractPlaceholders(
            from: "\(sourceSchedule.subject)\n\(sourceSchedule.textBody)"
        )
        return HStack(spacing: 8) {
            Text(s("rec_ai.ml.source_label"))
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkSecondary)
            Text(sourceSchedule.title.isEmpty ? sourceSchedule.subject : sourceSchedule.title)
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.medium)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)

            Spacer(minLength: 6)

            if glossaryCount > 0 {
                pill(sf("rec_ai.ml.glossary_badge", Int64(glossaryCount)), fg: palette.accentAi, bg: palette.accentAiSoft)
            }
            if !sourceTokens.isEmpty {
                pill(sf("rec_ai.ml.tokens_badge", Int64(sourceTokens.count)), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
            }
            Text(sourceSchedule.cadenceSummary(localeCode: localeCode))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, 8)
        .background(palette.canvasList.opacity(0.65))
    }

    private var controlsBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            HStack(spacing: 6) {
                Text(s("rec_ai.ml.target_lang"))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkSecondary)
                Picker("", selection: $targetLanguage) {
                    ForEach(TranslationTargetLanguage.allCases) { lang in
                        Text(lang.nativeName).tag(lang)
                    }
                }
                .labelsHidden()
                .controlSize(.small)
                .frame(width: 130)
            }

            HStack(spacing: 6) {
                Text(s("rec_ai.ml.tone"))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkSecondary)
                Picker("", selection: $tone) {
                    ForEach(RecurringAiTone.allCases) { item in
                        Text(item.localizedTitle(localeCode: localeCode)).tag(item)
                    }
                }
                .labelsHidden()
                .controlSize(.small)
                .frame(width: 120)
            }

            Spacer(minLength: 6)

            if !isAiEnabled && !isDemoActive {
                Button(s("rec_ai.drawer.open_ai_settings"), action: onOpenAiSettings)
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }

            Button(action: onRegenerate) {
                Label(s("rec_ai.ml.regenerate"), systemImage: "arrow.clockwise")
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(isGenerating)
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, 9)
        .background(palette.surfaceCard.opacity(0.65))
    }

    @ViewBuilder
    private var mainContent: some View {
        if isGenerating {
            VStack(spacing: PlumeMetrics.space2) {
                ProgressView().controlSize(.regular)
                Text(s("rec_ai.ml.generating"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let errorMessage {
            VStack(spacing: PlumeMetrics.space2) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(palette.accentDanger)
                Text(errorMessage)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.accentDanger)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 420)
                Button(s("rec_ai.ml.regenerate"), action: onRegenerate)
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let activeVariant = variant {
            loadedVariantBody(activeVariant)
        } else {
            VStack(spacing: PlumeMetrics.space2) {
                Image(systemName: "globe")
                    .font(.system(size: 24))
                    .foregroundStyle(palette.accentAi)
                Text(s("rec_ai.ml.empty_source"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func loadedVariantBody(_ activeVariant: RecurringAiLocalizedVariant) -> some View {
        let liveGuard = RecurringAiStrategistEngine.verifyTokenAndFactPreservation(
            sourceSubject: sourceSchedule.subject,
            sourceBody: sourceSchedule.textBody,
            localizedSubject: activeVariant.localizedSubject,
            localizedBody: activeVariant.localizedBody
        )
        return VStack(spacing: 0) {
            if !isAiEnabled && !isDemoActive {
                HStack(spacing: 6) {
                    Image(systemName: "info.circle.fill").font(.system(size: 11)).foregroundStyle(palette.accentAi)
                    Text(s("rec_ai.ml.ai_disabled_banner")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                    Spacer()
                }
                .padding(.horizontal, PlumeMetrics.space4)
                .padding(.vertical, 6)
                .background(palette.accentAiSoft.opacity(0.5))
                Divider().overlay(palette.borderSubtle)
            }

            HStack(spacing: 0) {
                localizedEditorPane(activeVariant)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                Divider().overlay(palette.borderSubtle)
                backTranslationPane(activeVariant)
                    .frame(width: 300)
                    .frame(maxHeight: .infinity)
                    .background(palette.canvasList.opacity(0.55))
            }

            Divider().overlay(palette.borderSubtle)
            tokenGuardBar(liveGuard)
        }
    }

    private func localizedEditorPane(_ activeVariant: RecurringAiLocalizedVariant) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(sf("rec_ai.ml.localized_pane", activeVariant.targetLanguage.nativeName))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                    if activeVariant.isDemoFallback {
                        pill(s("rec_ai.drawer.badge_demo"), fg: palette.accentWarning, bg: palette.accentWarningSoft)
                    } else if activeVariant.isFromCache {
                        pill(s("rec_ai.drawer.badge_cached"), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                    }
                    Spacer()
                    Button { onCopyLocalized(activeVariant) } label: {
                        Label(s("rec_ai.ml.copy_localized"), systemImage: "doc.on.doc")
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                }

                fieldHeader(s("rec_ai.ml.field_title"))
                TextField(
                    "",
                    text: Binding(
                        get: { variant?.localizedTitle ?? "" },
                        set: { variant?.localizedTitle = $0 }
                    )
                )
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 12))

                fieldHeader(s("rec_ai.ml.field_subject"))
                TextField(
                    "",
                    text: Binding(
                        get: { variant?.localizedSubject ?? "" },
                        set: { variant?.localizedSubject = $0 }
                    )
                )
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 12, weight: .medium))

                fieldHeader(s("rec_ai.ml.field_body"))
                TextEditor(
                    text: Binding(
                        get: { variant?.localizedBody ?? "" },
                        set: { variant?.localizedBody = $0 }
                    )
                )
                .font(.system(size: 12))
                .scrollContentBackground(.hidden)
                .padding(7)
                .frame(minHeight: 165, maxHeight: 220)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
            .padding(PlumeMetrics.space3 + 2)
        }
    }

    private func backTranslationPane(_ activeVariant: RecurringAiLocalizedVariant) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 5) {
                    Image(systemName: "character.bubble")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(palette.accentAi)
                    Text(sf("rec_ai.ml.back_pane", nativeLanguage.nativeName))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                }

                VStack(alignment: .leading, spacing: 6) {
                    if !activeVariant.backTranslationSubject.isEmpty {
                        Text(activeVariant.backTranslationSubject)
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.inkPrimary)
                            .textSelection(.enabled)
                    }
                    Text(activeVariant.backTranslationBody)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 0.75))

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 5) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(palette.accentPrimary)
                        Text(s("rec_ai.ml.cultural_note_title"))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.inkPrimary)
                    }
                    Text(activeVariant.culturalNote)
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(9)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft.opacity(0.45)))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.accentAi.opacity(0.22), lineWidth: 0.75))
            }
            .padding(PlumeMetrics.space3 + 2)
        }
    }

    private func tokenGuardBar(_ guardResult: RecurringAiTokenGuardResult) -> some View {
        let totalGuarded = guardResult.expectedTokens.count + guardResult.expectedFacts.count
        let missing = guardResult.missingTokens + guardResult.missingFacts
        let statusColor = guardResult.isFullyPreserved ? palette.accentSuccess : palette.accentWarning
        let statusText: String = {
            if totalGuarded == 0 {
                return s("rec_ai.ml.guard_none")
            }
            if guardResult.isFullyPreserved {
                return sf("rec_ai.ml.guard_ok", Int64(guardResult.expectedTokens.count), Int64(guardResult.expectedFacts.count))
            }
            return sf("rec_ai.ml.guard_missing", Int64(missing.count))
        }()

        return HStack(spacing: 8) {
            Image(systemName: guardResult.isFullyPreserved ? "checkmark.shield.fill" : "exclamationmark.triangle.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(statusColor)
            Text(s("rec_ai.ml.guard_title"))
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkPrimary)
            Text(statusText)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(statusColor)
                .lineLimit(1)

            if !missing.isEmpty {
                PlumeFlowLayout(horizontalSpacing: 4, verticalSpacing: 4) {
                    ForEach(missing, id: \.self) { item in
                        Text(item)
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(palette.accentWarning)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(Capsule().fill(palette.accentWarningSoft))
                    }
                }
            }

            Spacer(minLength: 4)

            if !missing.isEmpty {
                Button(s("rec_ai.ml.guard_reinsert"), action: onReinsertMissingTokens)
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, 8)
        .background(palette.surfaceSubtle.opacity(0.65))
    }

    private var footerBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Spacer(minLength: 4)

            Button {
                if let active = variant { onApplyCurrent(active) }
            } label: {
                Text(s("rec_ai.ml.action_apply"))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(variant == nil || isGenerating || isSavingClone)

            Button {
                if let active = variant { onStackBilingual(active) }
            } label: {
                Label(s("rec_ai.ml.action_stack"), systemImage: "square.stack.3d.up")
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(variant == nil || isGenerating || isSavingClone)

            Button {
                if let active = variant { onSaveClone(active) }
            } label: {
                Label(s("rec_ai.ml.action_clone"), systemImage: "plus.rectangle.on.rectangle")
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .disabled(variant == nil || isGenerating || isSavingClone)
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.surfaceCard)
    }

    private func fieldHeader(_ title: String) -> some View {
        Text(title)
            .plumeFont(PlumeTypography.timestamp)
            .fontWeight(.semibold)
            .foregroundStyle(palette.inkSecondary)
    }

    private func pill(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(fg)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Capsule().fill(bg))
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
    }
}
