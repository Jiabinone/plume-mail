import PlumeAppCore
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// Compact collapsible Atelier drawer embedded inside `KnowledgeVaultExportSheetView`
/// for synthesizing bilingual wiki briefs, YAML frontmatter tags, and `index.md` MOC summaries.
package struct KnowledgeVaultAiSynthesizerDrawerView: View {
    package let selectedNote: KnowledgeVaultNote?
    package let currentEnrichment: KnowledgeVaultAiEnrichment?
    package let totalFileCount: Int
    package let enrichedCount: Int
    package let isAiEnabled: Bool
    package let isDemoActive: Bool
    package let isRedactingPii: Bool
    package let isRunningSingle: Bool
    package let batchProgress: KnowledgeVaultAiBatchProgress
    package let errorMessage: String?
    package let localeCode: String

    @Binding package var style: KnowledgeVaultAiStyle
    @Binding package var targetLanguage: TranslationTargetLanguage
    @Binding package var includeFrontmatterTags: Bool

    package let onEnrichSelected: () -> Void
    package let onEnrichAll: () -> Void
    package let onCancelBatch: () -> Void
    package let onClearSelected: () -> Void
    package let onOpenInspector: () -> Void
    package let onOpenAiSettings: () -> Void
    package let onClose: () -> Void

    @Environment(\.plumePalette) private var palette

    package init(
        selectedNote: KnowledgeVaultNote?,
        currentEnrichment: KnowledgeVaultAiEnrichment?,
        totalFileCount: Int,
        enrichedCount: Int,
        isAiEnabled: Bool,
        isDemoActive: Bool,
        isRedactingPii: Bool,
        isRunningSingle: Bool,
        batchProgress: KnowledgeVaultAiBatchProgress,
        errorMessage: String?,
        localeCode: String,
        style: Binding<KnowledgeVaultAiStyle>,
        targetLanguage: Binding<TranslationTargetLanguage>,
        includeFrontmatterTags: Binding<Bool>,
        onEnrichSelected: @escaping () -> Void,
        onEnrichAll: @escaping () -> Void,
        onCancelBatch: @escaping () -> Void,
        onClearSelected: @escaping () -> Void,
        onOpenInspector: @escaping () -> Void,
        onOpenAiSettings: @escaping () -> Void,
        onClose: @escaping () -> Void
    ) {
        self.selectedNote = selectedNote
        self.currentEnrichment = currentEnrichment
        self.totalFileCount = totalFileCount
        self.enrichedCount = enrichedCount
        self.isAiEnabled = isAiEnabled
        self.isDemoActive = isDemoActive
        self.isRedactingPii = isRedactingPii
        self.isRunningSingle = isRunningSingle
        self.batchProgress = batchProgress
        self.errorMessage = errorMessage
        self.localeCode = localeCode
        self._style = style
        self._targetLanguage = targetLanguage
        self._includeFrontmatterTags = includeFrontmatterTags
        self.onEnrichSelected = onEnrichSelected
        self.onEnrichAll = onEnrichAll
        self.onCancelBatch = onCancelBatch
        self.onClearSelected = onClearSelected
        self.onOpenInspector = onOpenInspector
        self.onOpenAiSettings = onOpenAiSettings
        self.onClose = onClose
    }

    private func s(_ key: String) -> String {
        KnowledgeVaultAiL10n.string(key, localeCode: localeCode)
    }

    private func sf(_ key: String, _ args: CVarArg...) -> String {
        String(
            format: KnowledgeVaultAiL10n.string(key, localeCode: localeCode),
            locale: Locale(identifier: localeCode),
            arguments: args
        )
    }

    private var isSelectedMoc: Bool {
        selectedNote?.relativePath == "index.md"
    }

    package var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            headerRow
            controlsRow
            actionsRow

            if !isAiEnabled && !isDemoActive {
                aiDisabledBanner
            }

            if let errorMessage, !errorMessage.isEmpty {
                errorBanner(errorMessage)
            }
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, 10)
        .background(palette.surfaceCard.opacity(0.88))
    }

    // MARK: - Header Row

    private var headerRow: some View {
        HStack(spacing: 6) {
            Image(systemName: "sparkles")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(palette.accentAi)

            Text(s("vault_ai.drawer.title"))
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)

            statusBadge

            if totalFileCount > 0 {
                badgePill(
                    sf("vault_ai.drawer.enriched_count", Int64(enrichedCount), Int64(totalFileCount)),
                    fg: palette.inkSecondary,
                    bg: palette.surfaceSubtle
                )
            }

            if isRedactingPii {
                HStack(spacing: 3) {
                    Image(systemName: "lock.shield.fill")
                        .font(.system(size: 9))
                    Text(s("vault_ai.drawer.pii_guarded"))
                        .font(.system(size: 9.5, weight: .semibold))
                }
                .foregroundStyle(palette.accentSuccess)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Capsule().fill(palette.accentSuccessSoft))
                .lineLimit(1)
                .fixedSize()
            }

            Spacer(minLength: 4)

            languageMenu

            PlumeIconButton(
                systemImage: "xmark",
                isDisabled: false,
                size: 22,
                iconSize: 9.5,
                helpText: s("vault_ai.drawer.close"),
                accessibilityLabelText: s("vault_ai.drawer.close")
            ) {
                onClose()
            }
        }
    }

    @ViewBuilder
    private var statusBadge: some View {
        if isDemoActive && !isAiEnabled {
            badgePill(s("vault_ai.drawer.badge_demo"), fg: palette.accentWarning, bg: palette.accentWarningSoft)
        } else if let currentEnrichment {
            if currentEnrichment.fromCache {
                badgePill(s("vault_ai.drawer.badge_cached"), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
            } else if currentEnrichment.isHeuristicFallback {
                badgePill(s("vault_ai.drawer.badge_local"), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
            } else {
                badgePill(s("vault_ai.drawer.badge_live"), fg: palette.accentAi, bg: palette.accentAiSoft)
            }
        }
    }

    private var languageMenu: some View {
        Menu {
            ForEach(TranslationTargetLanguage.allCases) { lang in
                Button {
                    targetLanguage = lang
                } label: {
                    HStack {
                        Text(lang.nativeName)
                        if lang == targetLanguage {
                            Image(systemName: "checkmark")
                        }
                    }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "globe")
                    .font(.system(size: 10, weight: .medium))
                Text(targetLanguage.nativeName)
                    .font(.system(size: 10.5, weight: .medium))
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.system(size: 8, weight: .semibold))
            }
            .foregroundStyle(palette.inkPrimary)
            .padding(.horizontal, 7)
            .padding(.vertical, 3.5)
            .background(Capsule().fill(palette.surfaceSubtle))
            .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(s("vault_ai.drawer.lang_help"))
    }

    // MARK: - Style & YAML Row

    private var controlsRow: some View {
        HStack(spacing: PlumeMetrics.space2) {
            HStack(spacing: 2) {
                ForEach(KnowledgeVaultAiStyle.allCases) { item in
                    let isSelected = style == item
                    Button {
                        style = item
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: item.systemImage)
                                .font(.system(size: 9.5, weight: .semibold))
                            Text(item.localizedTitle(localeCode: localeCode))
                                .font(.system(size: 10.5, weight: isSelected ? .semibold : .regular))
                                .lineLimit(1)
                        }
                        .foregroundStyle(isSelected ? palette.inkPrimary : palette.inkSecondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                                .fill(isSelected ? palette.surfaceCardElevated : Color.clear)
                        )
                        .overlay(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                                .strokeBorder(isSelected ? palette.borderSubtle : Color.clear, lineWidth: 1)
                        )
                        .contentShape(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs))
                    }
                    .buttonStyle(.plain)
                    .help(item.localizedDescription(localeCode: localeCode))
                }
            }
            .padding(2.5)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))

            Spacer(minLength: 4)

            HStack(spacing: 5) {
                Text(s("vault_ai.drawer.yaml_toggle"))
                    .font(.system(size: 10.5))
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
                Toggle("", isOn: $includeFrontmatterTags)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.mini)
            }
            .help(s("vault_ai.drawer.yaml_help"))
        }
    }

    // MARK: - Actions & Batch Progress Row

    private var actionsRow: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Button {
                onEnrichSelected()
            } label: {
                HStack(spacing: 4) {
                    if isRunningSingle {
                        ProgressView()
                            .controlSize(.mini)
                            .scaleEffect(0.7)
                            .frame(width: 11, height: 11)
                    } else {
                        Image(systemName: "sparkles")
                            .font(.system(size: 10.5, weight: .semibold))
                    }
                    Text(singleEnrichButtonTitle)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .disabled(selectedNote == nil || isRunningSingle || batchProgress.isRunning)

            if batchProgress.isRunning {
                HStack(spacing: 6) {
                    ProgressView()
                        .controlSize(.mini)
                        .scaleEffect(0.72)
                    Text(
                        sf(
                            "vault_ai.drawer.batch_progress",
                            Int64(batchProgress.completed),
                            Int64(batchProgress.total),
                            batchProgress.currentTitle
                        )
                    )
                    .font(.system(size: 10.5))
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
                    .truncationMode(.tail)

                    Button {
                        onCancelBatch()
                    } label: {
                        Text(s("vault_ai.drawer.stop_batch"))
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .destructive, compact: true))
                }
            } else {
                Button {
                    onEnrichAll()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "square.stack.3d.up")
                            .font(.system(size: 10.5, weight: .semibold))
                        Text(sf("vault_ai.drawer.enrich_all", Int64(totalFileCount)))
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .disabled(totalFileCount == 0 || isRunningSingle)
            }

            Spacer(minLength: 4)

            if let currentEnrichment {
                factGuardChip(report: currentEnrichment.factGuard)

                Button {
                    onOpenInspector()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 10, weight: .semibold))
                        Text(s("vault_ai.drawer.inspect_edit"))
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))

                PlumeIconButton(
                    systemImage: "trash",
                    isDestructive: true,
                    isDisabled: batchProgress.isRunning || isRunningSingle,
                    size: 24,
                    iconSize: 10.5,
                    helpText: s("vault_ai.drawer.clear_note"),
                    accessibilityLabelText: s("vault_ai.drawer.clear_note")
                ) {
                    onClearSelected()
                }
            }
        }
    }

    private var singleEnrichButtonTitle: String {
        if isSelectedMoc {
            return s("vault_ai.drawer.enrich_moc")
        }
        return s(currentEnrichment == nil ? "vault_ai.drawer.enrich_note" : "vault_ai.drawer.reenrich_note")
    }

    private func factGuardChip(report: KnowledgeVaultAiFactGuardReport) -> some View {
        let verified = report.isVerified
        let fg = verified ? palette.accentSuccess : palette.accentWarning
        let bg = verified ? palette.accentSuccessSoft : palette.accentWarningSoft
        let label = verified
            ? s("vault_ai.guard.verified")
            : sf("vault_ai.guard.review", Int64(report.missingTokens.count))

        return HStack(spacing: 3.5) {
            Image(systemName: verified ? "checkmark.shield.fill" : "exclamationmark.triangle.fill")
                .font(.system(size: 9.5, weight: .semibold))
            Text(label)
                .font(.system(size: 10, weight: .semibold))
                .lineLimit(1)
        }
        .foregroundStyle(fg)
        .padding(.horizontal, 7)
        .padding(.vertical, 3.5)
        .background(Capsule().fill(bg))
        .fixedSize(horizontal: true, vertical: false)
    }

    // MARK: - Banners & Badges

    private var aiDisabledBanner: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "sparkles")
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(palette.accentAi)
            Text(s("vault_ai.drawer.ai_disabled_banner"))
                .font(.system(size: 10.5))
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            Button(s("vault_ai.drawer.open_ai_settings")) {
                onOpenAiSettings()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .fixedSize()
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft.opacity(0.45)))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.accentAi.opacity(0.24), lineWidth: 0.75))
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(palette.accentDanger)
            Text(message)
                .font(.system(size: 10.5))
                .foregroundStyle(palette.accentDanger)
                .lineLimit(2)
            Spacer()
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentDangerSoft))
    }

    private func badgePill(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .font(.system(size: 9.5, weight: .semibold))
            .foregroundStyle(fg)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule().fill(bg))
            .lineLimit(1)
            .fixedSize()
    }
}
