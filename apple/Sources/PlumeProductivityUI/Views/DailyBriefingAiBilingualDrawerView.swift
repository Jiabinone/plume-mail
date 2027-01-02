import AppKit
import PlumeAppCore
import PlumeModels
import PlumeProductivityKit
import SwiftUI

/// Collapsible Atelier bilingual executive companion rendered inside `InboxBriefingSheet`,
/// offering 7-language translation, Bilingual / Translated display mode, deterministic Fact Guard,
/// Markdown export, and one-click Team Handover Studio launch.
package struct DailyBriefingAiBilingualDrawerView: View {
    package let briefing: AiDailyBriefingResult
    package let handledIds: Set<String>
    package let translation: BriefingBilingualTranslation?
    @Binding package var targetLanguage: TranslationTargetLanguage
    @Binding package var displayMode: BriefingBilingualDisplayMode
    package let isTranslating: Bool
    package let errorMessage: String?
    package let isAiEnabled: Bool
    package let isDemoActive: Bool
    package let copiedMarkdown: Bool
    package let localeCode: String
    package let onSelectTargetLanguage: (TranslationTargetLanguage) -> Void
    package let onRegenerate: () -> Void
    package let onCopyBilingualMarkdown: () -> Void
    package let onOpenHandoverStudio: () -> Void
    package let onOpenAiSettings: () -> Void
    package let onClose: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    package init(
        briefing: AiDailyBriefingResult,
        handledIds: Set<String>,
        translation: BriefingBilingualTranslation?,
        targetLanguage: Binding<TranslationTargetLanguage>,
        displayMode: Binding<BriefingBilingualDisplayMode>,
        isTranslating: Bool,
        errorMessage: String?,
        isAiEnabled: Bool,
        isDemoActive: Bool,
        copiedMarkdown: Bool,
        localeCode: String,
        onSelectTargetLanguage: @escaping (TranslationTargetLanguage) -> Void,
        onRegenerate: @escaping () -> Void,
        onCopyBilingualMarkdown: @escaping () -> Void,
        onOpenHandoverStudio: @escaping () -> Void,
        onOpenAiSettings: @escaping () -> Void,
        onClose: @escaping () -> Void
    ) {
        self.briefing = briefing
        self.handledIds = handledIds
        self.translation = translation
        self._targetLanguage = targetLanguage
        self._displayMode = displayMode
        self.isTranslating = isTranslating
        self.errorMessage = errorMessage
        self.isAiEnabled = isAiEnabled
        self.isDemoActive = isDemoActive
        self.copiedMarkdown = copiedMarkdown
        self.localeCode = localeCode
        self.onSelectTargetLanguage = onSelectTargetLanguage
        self.onRegenerate = onRegenerate
        self.onCopyBilingualMarkdown = onCopyBilingualMarkdown
        self.onOpenHandoverStudio = onOpenHandoverStudio
        self.onOpenAiSettings = onOpenAiSettings
        self.onClose = onClose
    }

    private func s(_ key: String) -> String {
        DailyBriefingAiBilingualL10n.string(key, localeCode: localeCode)
    }

    private func sf(_ key: String, _ args: CVarArg...) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        let locale = Locale(identifier: isZh ? "zh_Hans" : "en")
        return String(format: s(key), locale: locale, arguments: args)
    }

    package var body: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusLg,
            padding: EdgeInsets(
                top: PlumeMetrics.space3 + 2,
                leading: PlumeMetrics.space4,
                bottom: PlumeMetrics.space3 + 2,
                trailing: PlumeMetrics.space4
            ),
            elevation: .card,
            accentBarColor: palette.accentAi
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                headerRow
                Rectangle().fill(palette.borderSubtle).frame(height: 1)

                if !isAiEnabled && !isDemoActive {
                    disabledAiNotice
                } else if isTranslating && translation == nil {
                    loadingState
                } else if let errorMessage, translation == nil {
                    errorBanner(errorMessage)
                } else if let translation {
                    if let errorMessage {
                        errorBanner(errorMessage)
                    }
                    translatedContent(translation)
                } else {
                    emptyState
                }

                Rectangle().fill(palette.borderSubtle).frame(height: 1)
                footerRow
            }
        }
    }

    // MARK: - Header

    private var headerRow: some View {
        HStack(spacing: PlumeMetrics.space2) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(palette.accentAiSoft)
                Image(systemName: "globe")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 24, height: 24)

            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(s("briefing.bilingual.drawer.title"))
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)

                    if let translation {
                        sourceBadge(translation)
                        factGuardPill(translation.factGuard)
                    }
                }
                Text(s("briefing.bilingual.drawer.subtitle"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            languagePickerMenu
            displayModeToggle

            PlumeIconButton(
                systemImage: "arrow.clockwise",
                isDisabled: isTranslating || (!isAiEnabled && !isDemoActive),
                size: 24,
                iconSize: 11,
                helpText: s("briefing.bilingual.drawer.regenerate"),
                accessibilityLabelText: s("briefing.bilingual.drawer.regenerate"),
                action: onRegenerate
            )

            PlumeIconButton(
                systemImage: "xmark",
                size: 24,
                iconSize: 10.5,
                helpText: s("briefing.bilingual.drawer.close"),
                accessibilityLabelText: s("briefing.bilingual.drawer.close"),
                action: onClose
            )
        }
    }

    private var languagePickerMenu: some View {
        Menu {
            ForEach(TranslationTargetLanguage.allCases) { lang in
                Button {
                    targetLanguage = lang
                    onSelectTargetLanguage(lang)
                } label: {
                    if targetLanguage == lang {
                        Label(lang.nativeName, systemImage: "checkmark")
                    } else {
                        Text(lang.nativeName)
                    }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "character.bubble")
                    .font(.system(size: 10, weight: .semibold))
                Text(targetLanguage.nativeName)
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.system(size: 8.5, weight: .semibold))
            }
            .foregroundStyle(palette.inkPrimary)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize(horizontal: true, vertical: false)
        .help(s("briefing.bilingual.drawer.target_lang"))
    }

    private var displayModeToggle: some View {
        HStack(spacing: 2) {
            ForEach(BriefingBilingualDisplayMode.allCases) { mode in
                let isSelected = displayMode == mode
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        displayMode = mode
                    }
                } label: {
                    Text(mode.title(localeCode: localeCode))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(isSelected ? .semibold : .medium)
                        .foregroundStyle(isSelected ? palette.inkPrimary : palette.inkSecondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1)
                                .fill(isSelected ? palette.surfaceCardElevated : Color.clear)
                        )
                }
                .buttonStyle(PlumePressButtonStyle())
                .focusEffectDisabled()
                .fixedSize(horizontal: true, vertical: false)
            }
        }
        .padding(2)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Body Content

    private func translatedContent(_ translation: BriefingBilingualTranslation) -> some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(translation.translatedHeadline)
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                    if isTranslating {
                        ProgressView()
                            .controlSize(.small)
                            .scaleEffect(0.65)
                    }
                }

                if displayMode == .bilingual {
                    Text("\(s("briefing.bilingual.drawer.original_headline")): \(translation.originalHeadline)")
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(PlumeMetrics.space2 + 2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle.opacity(0.65)))

            if !translation.factGuard.isClean && !translation.factGuard.missingTokens.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(palette.accentWarning)
                    Text(sf("briefing.bilingual.guard.missing", Int64(translation.factGuard.missingTokens.count)))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.accentWarning)
                    Text(translation.factGuard.missingTokens.prefix(5).joined(separator: " · "))
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentWarningSoft))
            }

            ForEach(translation.sections) { section in
                sectionBlock(section)
            }
        }
    }

    private func sectionBlock(_ section: BriefingTranslatedSection) -> some View {
        let accent = sectionAccent(for: section.kind)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Circle()
                    .fill(accent)
                    .frame(width: 6, height: 6)
                Text(section.translatedTitle)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                if displayMode == .bilingual,
                   section.originalTitle.caseInsensitiveCompare(section.translatedTitle) != .orderedSame {
                    Text("· \(section.originalTitle)")
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                Text("\(section.items.count)")
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
            }

            VStack(alignment: .leading, spacing: 6) {
                ForEach(section.items) { item in
                    let isHandled = handledIds.contains(item.messageId)
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 5) {
                            if item.urgency == .high {
                                badgePill(
                                    s("briefing.bilingual.drawer.urgent_tag"),
                                    fg: palette.accentDanger,
                                    bg: palette.accentDangerSoft
                                )
                            }
                            Text(item.senderName)
                                .plumeFont(PlumeTypography.timestamp)
                                .fontWeight(.semibold)
                                .foregroundStyle(palette.inkPrimary)
                                .lineLimit(1)
                            Text("— \(item.originalSubject)")
                                .plumeFont(PlumeTypography.timestamp)
                                .foregroundStyle(palette.inkTertiary)
                                .lineLimit(1)
                            Spacer(minLength: 4)
                            if isHandled {
                                badgePill(
                                    s("briefing.bilingual.drawer.handled_tag"),
                                    fg: palette.accentSuccess,
                                    bg: palette.accentSuccessSoft
                                )
                            }
                        }

                        Text(item.translatedSummary)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(isHandled ? palette.inkTertiary : palette.inkPrimary)
                            .fixedSize(horizontal: false, vertical: true)

                        if displayMode == .bilingual && !item.originalSummary.isEmpty {
                            Text(item.originalSummary)
                                .plumeFont(PlumeTypography.timestamp)
                                .foregroundStyle(palette.inkTertiary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(.horizontal, PlumeMetrics.space2 + 1)
                    .padding(.vertical, 6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 0.75))
                }
            }
        }
    }

    // MARK: - States & Footer

    private var disabledAiNotice: some View {
        HStack(spacing: PlumeMetrics.space3) {
            Image(systemName: "sparkles")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(palette.accentAi)
            VStack(alignment: .leading, spacing: 2) {
                Text(s("briefing.bilingual.disabled.title"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                Text(s("briefing.bilingual.disabled.subtitle"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 4)
            Button(s("briefing.bilingual.disabled.action"), action: onOpenAiSettings)
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
        }
        .padding(PlumeMetrics.space2 + 2)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft.opacity(0.45)))
    }

    private var loadingState: some View {
        HStack(spacing: PlumeMetrics.space2) {
            ProgressView().controlSize(.small)
            Text(s("briefing.bilingual.drawer.loading"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
        }
        .padding(.vertical, PlumeMetrics.space2)
    }

    private var emptyState: some View {
        Text(s("briefing.bilingual.drawer.empty"))
            .plumeFont(PlumeTypography.caption)
            .foregroundStyle(palette.inkSecondary)
            .padding(.vertical, PlumeMetrics.space1)
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 11))
                .foregroundStyle(palette.accentDanger)
            Text(message)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            Button(s("briefing.bilingual.drawer.retry"), action: onRegenerate)
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
        }
        .padding(8)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentDangerSoft))
    }

    private var footerRow: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Button(action: onCopyBilingualMarkdown) {
                Label(
                    s(copiedMarkdown ? "briefing.bilingual.drawer.copied_markdown" : "briefing.bilingual.drawer.copy_markdown"),
                    systemImage: copiedMarkdown ? "checkmark" : "doc.on.doc"
                )
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(translation == nil)

            Spacer(minLength: PlumeMetrics.space2)

            Button(action: onOpenHandoverStudio) {
                Label(s("briefing.bilingual.drawer.open_handover"), systemImage: "paperplane.fill")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .disabled(!isAiEnabled && !isDemoActive)
        }
    }

    // MARK: - Helpers

    private func sourceBadge(_ translation: BriefingBilingualTranslation) -> some View {
        if translation.isDemo {
            return badgePill(s("briefing.bilingual.drawer.badge.demo"), fg: palette.accentWarning, bg: palette.accentWarningSoft)
        } else if translation.fromCache {
            return badgePill(s("briefing.bilingual.drawer.badge.cached"), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
        }
        return badgePill(s("briefing.bilingual.drawer.badge.live"), fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
    }

    private func factGuardPill(_ report: BriefingFactGuardReport) -> some View {
        let label: String
        let fg: Color
        let bg: Color
        if report.checkedTokens.isEmpty {
            label = s("briefing.bilingual.guard.none")
            fg = palette.inkSecondary
            bg = palette.surfaceSubtle
        } else if report.isClean {
            label = sf("briefing.bilingual.guard.clean", Int64(report.preservedCount), Int64(report.checkedTokens.count))
            fg = palette.accentSuccess
            bg = palette.accentSuccessSoft
        } else {
            label = sf("briefing.bilingual.guard.missing", Int64(report.missingTokens.count))
            fg = palette.accentWarning
            bg = palette.accentWarningSoft
        }
        return badgePill(label, fg: fg, bg: bg)
    }

    private func badgePill(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(fg)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule().fill(bg))
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
    }

    private func sectionAccent(for kind: BriefingSectionKind) -> Color {
        switch kind {
        case .urgentReplies: palette.accentDanger
        case .billsAndDeliveries: palette.accentPrimary
        case .followUps: palette.accentOtp
        case .highlights: palette.accentAi
        }
    }
}
