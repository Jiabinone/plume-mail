import PlumeAppCore
import PlumeAttachmentsKit
import PlumeModels
import SwiftUI

/// Compact Atelier collapsible card embedded in the right detail pane of
/// `LocalArchiveInspectorSheetView`, showing instant paragraph-level bilingual
/// translation, executive brief bullets, glossary status, and Archive Fact Guard.
package struct LocalArchiveAiDrawerView: View {
    @Bindable package var store: AppStore
    package let message: LocalArchiveMessage
    @Binding package var targetLanguage: TranslationTargetLanguage
    @Binding package var layout: LocalArchiveTranslationLayout
    package let translation: LocalArchiveMessageAiTranslation?
    package let isFromCache: Bool
    package let isLoading: Bool
    package let errorMessage: String?
    package let onRunTranslation: () -> Void
    package let onRegenerate: () -> Void
    package let onCopyTranslation: () -> Void
    package let onExportTranslation: ((LocalArchiveSingleExportFormat) -> Void)?
    package let onOpenHistorian: () -> Void
    package let onOpenAiSettings: () -> Void
    package let onClose: () -> Void

    @Environment(\.plumePalette) private var palette

    private var localeCode: String { store.effectiveLocaleCode }
    private var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }
    private var isAiLive: Bool { store.settings.ai.enabled }

    package init(
        store: AppStore,
        message: LocalArchiveMessage,
        targetLanguage: Binding<TranslationTargetLanguage>,
        layout: Binding<LocalArchiveTranslationLayout>,
        translation: LocalArchiveMessageAiTranslation?,
        isFromCache: Bool,
        isLoading: Bool,
        errorMessage: String?,
        onRunTranslation: @escaping () -> Void,
        onRegenerate: @escaping () -> Void,
        onCopyTranslation: @escaping () -> Void,
        onOpenHistorian: @escaping () -> Void,
        onOpenAiSettings: @escaping () -> Void,
        onClose: @escaping () -> Void,
        onExportTranslation: ((LocalArchiveSingleExportFormat) -> Void)? = nil
    ) {
        self.store = store
        self.message = message
        self._targetLanguage = targetLanguage
        self._layout = layout
        self.translation = translation
        self.isFromCache = isFromCache
        self.isLoading = isLoading
        self.errorMessage = errorMessage
        self.onRunTranslation = onRunTranslation
        self.onRegenerate = onRegenerate
        self.onCopyTranslation = onCopyTranslation
        self.onExportTranslation = onExportTranslation
        self.onOpenHistorian = onOpenHistorian
        self.onOpenAiSettings = onOpenAiSettings
        self.onClose = onClose
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)

            if !isDemoActive && !isAiLive {
                aiDisabledStrip
                Divider().overlay(palette.borderSubtle)
            }

            if isLoading {
                loadingBody
            } else if let errorMessage {
                errorBody(errorMessage)
            } else if let translation {
                controlSubBar(translation)
                Divider().overlay(palette.borderSubtle)
                translatedContentScroll(translation)
            } else {
                emptyBody
            }
        }
        .background(palette.canvasList)
    }

    // MARK: - Header & Controls

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "sparkles")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(palette.accentAi)

            Text(l("local_archive_ai.drawer.title"))
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)

            statusBadge

            Spacer(minLength: 4)

            Picker("", selection: $targetLanguage) {
                ForEach(TranslationTargetLanguage.allCases) { lang in
                    Text(lang.nativeName).tag(lang)
                }
            }
            .labelsHidden()
            .controlSize(.small)
            .frame(width: 96)
            .help(l("local_archive_ai.drawer.language_help"))

            Button(action: onOpenHistorian) {
                HStack(spacing: 4) {
                    Image(systemName: "clock.arrow.trianglehead.counterclockwise.rotate.90")
                        .font(.system(size: 10, weight: .semibold))
                    Text(l("local_archive_ai.drawer.open_historian"))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .lineLimit(1)
                }
                .foregroundStyle(palette.accentAi)
                .padding(.horizontal, 8)
                .padding(.vertical, 3.5)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft))
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
            .fixedSize(horizontal: true, vertical: false)

            PlumeIconButton(
                systemImage: "arrow.clockwise",
                size: 22,
                iconSize: 10,
                helpText: l("local_archive_ai.drawer.refresh_help"),
                accessibilityLabelText: l("local_archive_ai.drawer.refresh_help"),
                action: onRegenerate
            )
            .disabled(isLoading)

            PlumeIconButton(
                systemImage: "xmark",
                size: 22,
                iconSize: 10,
                helpText: l("local_archive_ai.drawer.close_help"),
                accessibilityLabelText: l("local_archive_ai.drawer.close_help"),
                action: onClose
            )
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, 7)
        .background(palette.surfaceCard)
    }

    @ViewBuilder
    private var statusBadge: some View {
        if let translation {
            if isFromCache {
                pill(l("local_archive_ai.badge.cached"), fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
            } else if isDemoActive {
                pill(l("local_archive_ai.badge.demo"), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
            } else if translation.isHeuristicFallback {
                pill(l("local_archive_ai.badge.local"), fg: palette.accentWarning, bg: palette.accentWarningSoft)
            } else {
                pill(l("local_archive_ai.badge.live"), fg: palette.accentAi, bg: palette.accentAiSoft)
            }
        }
    }

    private func controlSubBar(_ tr: LocalArchiveMessageAiTranslation) -> some View {
        HStack(spacing: PlumeMetrics.space2) {
            HStack(spacing: 2) {
                ForEach(LocalArchiveTranslationLayout.allCases) { option in
                    let active = layout == option
                    Button { layout = option } label: {
                        Text(l(option.l10nKey))
                            .font(.system(size: 10.5, weight: active ? .semibold : .medium))
                            .foregroundStyle(active ? palette.inkPrimary : palette.inkSecondary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3.5)
                            .background(
                                PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                                    .fill(active ? palette.surfaceCardElevated : Color.clear)
                            )
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(2)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))

            let sourceLang = TranslationTargetLanguage.from(code: tr.detectedSourceLanguage)
            pill(
                lf("local_archive_ai.badge.source_lang", sourceLang.nativeName),
                fg: palette.inkSecondary,
                bg: palette.surfaceCard
            )

            if tr.glossaryTermCount > 0 {
                pill(
                    lf("local_archive_ai.badge.glossary", Int64(tr.glossaryTermCount)),
                    fg: palette.accentAi,
                    bg: palette.accentAiSoft
                )
            }

            factGuardBadge(tr.factGuard)

            Spacer(minLength: 4)

            Button(action: onCopyTranslation) {
                HStack(spacing: 4) {
                    Image(systemName: "doc.on.doc")
                        .font(.system(size: 10, weight: .semibold))
                    Text(l("local_archive_ai.drawer.copy_translation"))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.medium)
                        .lineLimit(1)
                }
                .foregroundStyle(palette.inkPrimary)
                .padding(.horizontal, 8)
                .padding(.vertical, 3.5)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
            .fixedSize(horizontal: true, vertical: false)

            if let onExportTranslation {
                Menu {
                    Button {
                        onExportTranslation(.markdown)
                    } label: {
                        Label(l("local_archive_ai.drawer.export_md"), systemImage: "doc.richtext")
                    }
                    Button {
                        onExportTranslation(.plainText)
                    } label: {
                        Label(l("local_archive_ai.drawer.export_txt"), systemImage: "doc.plaintext")
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "square.and.arrow.up")
                            .font(.system(size: 10, weight: .semibold))
                        Text(l("local_archive_ai.drawer.export_menu"))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.medium)
                            .lineLimit(1)
                    }
                    .foregroundStyle(palette.inkPrimary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3.5)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                }
                .menuStyle(.borderlessButton)
                .fixedSize(horizontal: true, vertical: false)
            }
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, 6)
    }

    @ViewBuilder
    private func factGuardBadge(_ guardReport: LocalArchiveFactGuardReport) -> some View {
        if guardReport.totalCount == 0 {
            EmptyView()
        } else if guardReport.allPreserved {
            pill(
                lf("local_archive_ai.guard.short_ok", Int64(guardReport.preservedCount), Int64(guardReport.totalCount)),
                fg: palette.accentSuccess,
                bg: palette.accentSuccessSoft
            )
            .help(lf("local_archive_ai.guard.clean", Int64(guardReport.totalCount)))
        } else {
            let missing = guardReport.missingTokens.map(\.token).joined(separator: ", ")
            pill(
                lf("local_archive_ai.guard.short_warn", Int64(guardReport.preservedCount), Int64(guardReport.totalCount)),
                fg: palette.accentWarning,
                bg: palette.accentWarningSoft
            )
            .help(lf("local_archive_ai.guard.warning", Int64(guardReport.preservedCount), Int64(guardReport.totalCount), missing))
        }
    }

    private var aiDisabledStrip: some View {
        HStack(spacing: 8) {
            Image(systemName: "cpu")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(palette.accentWarning)
            Text(l("local_archive_ai.ai_disabled.banner"))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(2)
            Spacer(minLength: 4)
            Button(l("local_archive_ai.ai_disabled.open_settings"), action: onOpenAiSettings)
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .foregroundStyle(palette.accentPrimary)
                .buttonStyle(.plain)
                .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, 6)
        .background(palette.accentWarningSoft)
    }

    // MARK: - Content Body

    private func translatedContentScroll(_ tr: LocalArchiveMessageAiTranslation) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                if !tr.briefBullets.isEmpty || !tr.keyFacts.isEmpty {
                    briefAndFactsCard(tr)
                }

                if !tr.translatedSubject.isEmpty {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(l("local_archive_ai.drawer.subject_label"))
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(palette.inkTertiary)
                            .textCase(.uppercase)
                        Text(tr.translatedSubject)
                            .plumeFont(PlumeTypography.callout)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.inkPrimary)
                            .textSelection(.enabled)
                    }
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                }

                ForEach(tr.paragraphs) { pair in
                    paragraphRowCard(pair)
                }

                if tr.wasTruncated {
                    HStack(spacing: 5) {
                        Image(systemName: "info.circle")
                            .font(.system(size: 10.5))
                            .foregroundStyle(palette.inkTertiary)
                        Text(l("local_archive_ai.drawer.truncated_notice"))
                            .font(.system(size: 10.5))
                            .foregroundStyle(palette.inkTertiary)
                    }
                }
            }
            .padding(PlumeMetrics.space3)
        }
    }

    private func briefAndFactsCard(_ tr: LocalArchiveMessageAiTranslation) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(l("local_archive_ai.drawer.brief_heading"))
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(palette.accentAi)
                .textCase(.uppercase)

            ForEach(Array(tr.briefBullets.enumerated()), id: \.offset) { _, bullet in
                HStack(alignment: .top, spacing: 5) {
                    Text("•")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(palette.accentAi)
                    Text(bullet)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                }
            }

            if !tr.keyFacts.isEmpty {
                AttachmentFlowLayout(horizontalSpacing: 5, verticalSpacing: 4) {
                    ForEach(tr.keyFacts) { fact in
                        HStack(spacing: 4) {
                            Image(systemName: fact.kind.sfSymbolName)
                                .font(.system(size: 9.5, weight: .semibold))
                            Text("\(fact.label): \(fact.value)")
                                .font(.system(size: 10.5, weight: .medium))
                        }
                        .foregroundStyle(palette.inkPrimary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .background(Capsule().fill(palette.surfaceSubtle))
                    }
                }
                .padding(.top, 2)
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft.opacity(0.45)))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.accentAi.opacity(0.24), lineWidth: 1))
    }

    private func paragraphRowCard(_ pair: LocalArchiveBilingualParagraph) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            if layout == .bilingual {
                HStack(alignment: .top, spacing: PlumeMetrics.space3) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(l("local_archive_ai.drawer.source_label"))
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(palette.inkTertiary)
                            .textCase(.uppercase)
                        Text(pair.sourceText)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .textSelection(.enabled)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    Rectangle()
                        .fill(palette.borderSubtle)
                        .frame(width: 1)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(l("local_archive_ai.drawer.translated_label"))
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(palette.accentAi)
                            .textCase(.uppercase)
                        Text(pair.translatedText)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                            .textSelection(.enabled)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                Text(pair.translatedText)
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.canvasDetail))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - States

    private var loadingBody: some View {
        HStack(spacing: 8) {
            ProgressView().controlSize(.small)
            Text(l("local_archive_ai.drawer.loading"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
            Spacer()
        }
        .padding(PlumeMetrics.space4)
    }

    private func errorBody(_ msg: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 12))
                .foregroundStyle(palette.accentDanger)
            Text(msg)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.accentDanger)
                .lineLimit(2)
            Spacer()
            Button(l("local_archive_ai.drawer.retry"), action: onRunTranslation)
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
        }
        .padding(PlumeMetrics.space3)
    }

    private var emptyBody: some View {
        HStack(spacing: 10) {
            Text(l("local_archive_ai.drawer.empty"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
            Spacer()
            Button(l("local_archive_ai.drawer.run_now"), action: onRunTranslation)
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
        }
        .padding(PlumeMetrics.space3)
    }

    // MARK: - Helpers

    private func pill(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(fg)
            .padding(.horizontal, 6.5)
            .padding(.vertical, 2)
            .background(Capsule().fill(bg))
            .fixedSize(horizontal: true, vertical: false)
    }

    private func l(_ key: String) -> String {
        LocalArchiveAiL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        String(
            format: LocalArchiveAiL10n.string(key, localeCode: localeCode),
            locale: Locale(identifier: localeCode),
            arguments: args
        )
    }
}
