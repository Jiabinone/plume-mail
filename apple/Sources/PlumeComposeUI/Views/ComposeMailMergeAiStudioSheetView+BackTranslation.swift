import PlumeAppCore
import PlumeComposeKit
import PlumeModels
import SwiftUI

/// Debounced auto-refresh back-translation helpers and verification pane for
/// `ComposeMailMergeAiStudioSheetView`.
extension ComposeMailMergeAiStudioSheetView {
    static let autoRefreshDebounceDuration: Duration = .milliseconds(1200)

    func backTranslationPane(for variant: MailMergeLocalizedVariant) -> some View {
        let cardShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        let uiLang = MailMergeAiLanguage.uiTargetLanguage(localeCode: localeCode)
        let isBusy = generatingLanguages.contains(selectedLanguage)
        let isBackTranslationDirty = dirtyBackTranslationLanguages.contains(selectedLanguage)
            && variant.backTranslatedSubject != nil
            && variant.backTranslatedBody != nil

        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text(l("merge_ai.inspector.back_translation"))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkSecondary)
                Spacer()
                if isBackTranslationDirty {
                    badgePill(
                        l("merge_ai.inspector.back_translation_stale"),
                        fg: palette.accentWarning,
                        bg: palette.accentWarningSoft
                    )
                    .help(l("merge_ai.inspector.back_translation_stale_hint"))
                }
                badgePill(
                    lf("merge_ai.inspector.back_translation_lang_fmt", uiLang.nativeLabel),
                    fg: palette.accentAi,
                    bg: palette.accentAiSoft
                )
            }

            if let backSubj = variant.backTranslatedSubject, let backBody = variant.backTranslatedBody {
                ScrollView(.vertical) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(backSubj)
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.inkPrimary)
                            .textSelection(.enabled)
                        Divider().overlay(palette.borderSubtle)
                        Text(backBody)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                            .textSelection(.enabled)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: .infinity)
            } else {
                Text(l("merge_ai.inspector.back_translation_empty"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkTertiary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            }

            HStack(spacing: 8) {
                Toggle(isOn: $autoRefreshBackTranslation) {
                    Text(l("merge_ai.inspector.back_translation_auto_refresh"))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                }
                .toggleStyle(.switch)
                .controlSize(.mini)
                .disabled(!canRunAiOrDemo)
                .help(l("merge_ai.inspector.back_translation_auto_refresh_help"))

                Spacer(minLength: 4)

                Button {
                    let lang = selectedLanguage
                    cancelAutoRefreshBackTranslation()
                    Task {
                        await onRefreshBackTranslation(lang)
                        dirtyBackTranslationLanguages.remove(lang)
                    }
                } label: {
                    Label(l("merge_ai.inspector.back_translation_refresh"), systemImage: "arrow.clockwise")
                }
                .buttonStyle(SettingsActionButtonStyle(variant: isBackTranslationDirty ? .primary : .secondary, compact: true))
                .disabled(!canRunAiOrDemo || isBusy)
            }
        }
        .padding(PlumeMetrics.space2 + 2)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(cardShape.fill(palette.surfaceCard))
        .overlay(cardShape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    func handleLocalizedVariantEdited(for lang: MailMergeAiLanguage) {
        dirtyBackTranslationLanguages.insert(lang)
        onAuditVariant(lang)
        scheduleAutoRefreshBackTranslationIfNeeded(for: lang)
    }

    func scheduleAutoRefreshBackTranslationIfNeeded(for lang: MailMergeAiLanguage) {
        cancelAutoRefreshBackTranslation()
        guard autoRefreshBackTranslation,
              canRunAiOrDemo,
              !generatingLanguages.contains(lang) else {
            return
        }
        autoRefreshTask = Task { @MainActor in
            try? await Task.sleep(for: Self.autoRefreshDebounceDuration)
            guard !Task.isCancelled,
                  autoRefreshBackTranslation,
                  selectedLanguage == lang,
                  dirtyBackTranslationLanguages.contains(lang),
                  canRunAiOrDemo,
                  !generatingLanguages.contains(lang) else {
                return
            }
            await onRefreshBackTranslation(lang)
            guard !Task.isCancelled else { return }
            dirtyBackTranslationLanguages.remove(lang)
            autoRefreshTask = nil
        }
    }

    func cancelAutoRefreshBackTranslation() {
        autoRefreshTask?.cancel()
        autoRefreshTask = nil
    }
}
