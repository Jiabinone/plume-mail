import PlumeAppCore
import PlumeModels
import PlumeProductivityKit
import SwiftUI

/// Atelier popover for inspecting, customizing, and inserting 4 context-aware bilingual
/// AI smart reply chips with stance switching, language selection, and native-language glosses.
package struct QuickReplyAiChipsPopoverView: View {
    package let state: QuickReplyAiChipsState
    package let localeCode: String
    package let isDemoMode: Bool
    package let isAiEnabled: Bool
    package let onSelectTargetLanguage: (TranslationTargetLanguage) -> Void
    package let onSelectStance: (QuickReplyAiStance) -> Void
    package let onRegenerate: () -> Void
    package let onInsertChip: (QuickReplyAiChip) -> Void
    package let onExpandChipToCompose: (QuickReplyAiChip) -> Void
    package let onDismiss: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    package init(
        state: QuickReplyAiChipsState,
        localeCode: String,
        isDemoMode: Bool,
        isAiEnabled: Bool,
        onSelectTargetLanguage: @escaping (TranslationTargetLanguage) -> Void,
        onSelectStance: @escaping (QuickReplyAiStance) -> Void,
        onRegenerate: @escaping () -> Void,
        onInsertChip: @escaping (QuickReplyAiChip) -> Void,
        onExpandChipToCompose: @escaping (QuickReplyAiChip) -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.state = state
        self.localeCode = localeCode
        self.isDemoMode = isDemoMode
        self.isAiEnabled = isAiEnabled
        self.onSelectTargetLanguage = onSelectTargetLanguage
        self.onSelectStance = onSelectStance
        self.onRegenerate = onRegenerate
        self.onInsertChip = onInsertChip
        self.onExpandChipToCompose = onExpandChipToCompose
        self.onDismiss = onDismiss
    }

    package var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            headerSection

            Divider()
                .overlay(palette.borderSubtle)

            controlsSection

            Divider()
                .overlay(palette.borderSubtle)

            contentSection

            Divider()
                .overlay(palette.borderSubtle)

            footerSection
        }
        .frame(width: 428)
        .background(palette.surfaceCard)
        .presentationBackground(palette.surfaceCard)
    }

    // MARK: - Header

    private var headerSection: some View {
        HStack(alignment: .top, spacing: PlumeMetrics.space2) {
            ZStack {
                RoundedRectangle(cornerRadius: PlumeMetrics.radiusSm, style: .continuous)
                    .fill(palette.accentAiSoft)
                    .frame(width: 28, height: 28)
                Image(systemName: "sparkles")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(QuickReplyAiChipsL10n.string("ai_chips.studio.title", localeCode: localeCode))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)

                    sourceBadge
                }

                Text(QuickReplyAiChipsL10n.string("ai_chips.studio.subtitle", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(2)
            }

            Spacer(minLength: 4)

            PlumeIconButton(
                systemImage: "xmark",
                size: 24,
                iconSize: 10.5,
                helpText: QuickReplyAiChipsL10n.string("ai_chips.studio.close", localeCode: localeCode),
                accessibilityLabelText: QuickReplyAiChipsL10n.string("ai_chips.studio.close", localeCode: localeCode),
                action: onDismiss
            )
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, PlumeMetrics.space3)
    }

    private var sourceBadge: some View {
        let isDemoBadge = (state.activeChipSet?.isDemoFallback ?? (!isAiEnabled && isDemoMode))
        let labelKey = isDemoBadge ? "ai_chips.studio.badge.demo" : "ai_chips.studio.badge.ai"
        let tint = isDemoBadge ? palette.accentPrimary : palette.accentAi
        let soft = isDemoBadge ? palette.accentPrimarySoft : palette.accentAiSoft
        return Text(QuickReplyAiChipsL10n.string(labelKey, localeCode: localeCode))
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(tint)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule().fill(soft))
            .overlay(Capsule().strokeBorder(tint.opacity(0.25), lineWidth: 0.75))
    }

    // MARK: - Controls (Language + Stance)

    private var controlsSection: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: PlumeMetrics.space2) {
                detectedSenderPill
                Spacer(minLength: 4)
                targetLanguageMenu
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(QuickReplyAiChipsL10n.string("ai_chips.studio.stance_label", localeCode: localeCode))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkTertiary)

                PlumeFlowLayout(horizontalSpacing: 5, verticalSpacing: 5) {
                    ForEach(QuickReplyAiStance.allCases) { stance in
                        stancePill(stance)
                    }
                }
            }
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, 10)
        .background(palette.surfaceSubtle.opacity(0.55))
    }

    private var detectedSenderPill: some View {
        let shape = Capsule()
        return HStack(spacing: 4) {
            Image(systemName: "waveform.and.magnifyingglass")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(palette.inkTertiary)
            Text(
                QuickReplyAiChipsL10n.format(
                    "ai_chips.studio.detected_lang",
                    localeCode: localeCode,
                    state.detectedSourceLanguage.nativeName
                )
            )
            .plumeFont(PlumeTypography.timestamp)
            .foregroundStyle(palette.inkSecondary)
            .lineLimit(1)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3.5)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private var targetLanguageMenu: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        let isMatched = state.selectedTargetLanguage == state.detectedSourceLanguage
        return Menu {
            Button {
                onSelectTargetLanguage(state.detectedSourceLanguage)
            } label: {
                let title = QuickReplyAiChipsL10n.format(
                    "ai_chips.studio.match_sender",
                    localeCode: localeCode,
                    state.detectedSourceLanguage.nativeName
                )
                if isMatched {
                    Label(title, systemImage: "checkmark")
                } else {
                    Label(title, systemImage: "globe")
                }
            }

            Divider()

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
        } label: {
            HStack(spacing: 5) {
                Text(QuickReplyAiChipsL10n.string("ai_chips.studio.target_lang", localeCode: localeCode))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                Text(state.selectedTargetLanguage.nativeName)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(isMatched ? palette.accentPrimary : palette.accentAi)
                Image(systemName: "chevron.down")
                    .font(.system(size: 8.5, weight: .semibold))
                    .foregroundStyle(palette.inkTertiary)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(shape.fill(palette.surfaceCard))
            .overlay(
                shape.strokeBorder(
                    (isMatched ? palette.accentPrimary : palette.accentAi).opacity(0.28),
                    lineWidth: 1
                )
            )
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .focusEffectDisabled()
        .disabled(state.isLoading)
        .fixedSize()
    }

    private func stancePill(_ stance: QuickReplyAiStance) -> some View {
        let isSelected = state.selectedStance == stance
        let shape = Capsule()
        return Button {
            onSelectStance(stance)
        } label: {
            HStack(spacing: 4) {
                Image(systemName: stance.sfSymbol)
                    .font(.system(size: 10, weight: .semibold))
                Text(stance.localizedTitle(localeCode: localeCode))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(isSelected ? .semibold : .medium)
                    .lineLimit(1)
            }
            .foregroundStyle(isSelected ? palette.accentAi : palette.inkSecondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(shape.fill(isSelected ? palette.accentAiSoft : palette.surfaceCard))
            .overlay(
                shape.strokeBorder(
                    isSelected ? palette.accentAi.opacity(0.45) : palette.borderSubtle,
                    lineWidth: 1
                )
            )
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
        .focusEffectDisabled()
        .disabled(state.isLoading)
        .help(stance.localizedSubtitle(localeCode: localeCode))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    // MARK: - Body Content

    @ViewBuilder
    private var contentSection: some View {
        if let error = state.errorMessage, !error.isEmpty {
            errorStateView(error)
        } else if state.isLoading {
            loadingStateView
        } else if state.displayedChips.isEmpty {
            emptyStateView
        } else {
            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                    ForEach(state.displayedChips) { chip in
                        QuickReplyAiChipCardView(
                            chip: chip,
                            targetLanguage: state.activeChipSet?.targetLanguage ?? state.selectedTargetLanguage,
                            localeCode: localeCode,
                            onInsert: { onInsertChip(chip) },
                            onExpand: { onExpandChipToCompose(chip) }
                        )
                    }
                }
                .padding(PlumeMetrics.space3)
            }
            .frame(maxHeight: 376)
        }
    }

    private var loadingStateView: some View {
        VStack(spacing: PlumeMetrics.space2) {
            ProgressView()
                .controlSize(.small)
            Text(
                QuickReplyAiChipsL10n.format(
                    "ai_chips.studio.loading",
                    localeCode: localeCode,
                    state.selectedTargetLanguage.nativeName
                )
            )
            .plumeFont(PlumeTypography.callout)
            .foregroundStyle(palette.inkSecondary)
            .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 36)
        .padding(.horizontal, PlumeMetrics.space4)
    }

    private var emptyStateView: some View {
        VStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "sparkles.rectangle.stack")
                .font(.system(size: 24, weight: .medium))
                .foregroundStyle(palette.accentAi)
            Text(QuickReplyAiChipsL10n.string("ai_chips.studio.empty.title", localeCode: localeCode))
                .plumeFont(PlumeTypography.cardTitle)
                .foregroundStyle(palette.inkPrimary)
            Text(QuickReplyAiChipsL10n.string("ai_chips.studio.empty.subtitle", localeCode: localeCode))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            PlumeSubtlePillButton(
                title: QuickReplyAiChipsL10n.string("ai_chips.studio.empty.cta", localeCode: localeCode),
                systemImage: "sparkles",
                prominentTint: palette.accentAi,
                action: onRegenerate
            )
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
        .padding(.horizontal, PlumeMetrics.space4)
    }

    private func errorStateView(_ message: String) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(alignment: .top, spacing: PlumeMetrics.space2) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 13))
                    .foregroundStyle(palette.accentWarning)
                    .padding(.top, 1)
                Text(message)
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(PlumeMetrics.space3)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(shape.fill(palette.accentWarningSoft))
            .overlay(shape.strokeBorder(palette.accentWarning.opacity(0.30), lineWidth: 1))

            if !state.isCloudBlockedByPrivacy {
                HStack {
                    Spacer()
                    PlumeSubtlePillButton(
                        title: QuickReplyAiChipsL10n.string("ai_chips.studio.regenerate", localeCode: localeCode),
                        systemImage: "arrow.clockwise",
                        action: onRegenerate
                    )
                }
            }
        }
        .padding(PlumeMetrics.space3)
    }

    // MARK: - Footer

    private var footerSection: some View {
        HStack(spacing: PlumeMetrics.space2) {
            if state.isCloudBlockedByPrivacy {
                Label(
                    QuickReplyAiChipsL10n.string("ai_chips.studio.privacy_note", localeCode: localeCode),
                    systemImage: "lock.shield.fill"
                )
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.accentWarning)
                .lineLimit(1)
            } else {
                Text(state.selectedStance.localizedSubtitle(localeCode: localeCode))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                    .lineLimit(1)
            }

            Spacer(minLength: 6)

            PlumeSubtlePillButton(
                title: QuickReplyAiChipsL10n.string("ai_chips.studio.regenerate", localeCode: localeCode),
                systemImage: "arrow.clockwise",
                isLoading: state.isLoading,
                isDisabled: state.isCloudBlockedByPrivacy,
                action: onRegenerate
            )
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, 9)
        .background(palette.surfaceSubtle.opacity(0.35))
    }
}

// MARK: - Bilingual Chip Card

private struct QuickReplyAiChipCardView: View {
    let chip: QuickReplyAiChip
    let targetLanguage: TranslationTargetLanguage
    let localeCode: String
    let onInsert: () -> Void
    let onExpand: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovering: Bool = false

    private var intentAccent: (fg: Color, bg: Color) {
        switch chip.intent {
        case .affirm: (palette.accentSuccess, palette.accentSuccessSoft)
        case .clarify: (palette.accentPrimary, palette.accentPrimarySoft)
        case .negotiate: (palette.accentAi, palette.accentAiSoft)
        case .deferReply: (palette.accentWarning, palette.accentWarningSoft)
        }
    }

    var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: 6) {
                HStack(spacing: 4) {
                    Image(systemName: chip.icon)
                        .font(.system(size: 10.5, weight: .semibold))
                    Text(chip.intent.localizedTitle(localeCode: localeCode))
                        .font(.system(size: 10.5, weight: .semibold))
                }
                .foregroundStyle(intentAccent.fg)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Capsule().fill(intentAccent.bg))

                Text(chip.label)
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)

                Spacer(minLength: 4)

                Text(targetLanguage.nativeName)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(palette.inkTertiary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(palette.surfaceSubtle))
            }

            Text(chip.replyBody)
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)

            if !chip.nativeGloss.isEmpty {
                HStack(alignment: .top, spacing: 5) {
                    Image(systemName: "translate")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(palette.accentAi)
                        .padding(.top, 2)
                    Text("\(QuickReplyAiChipsL10n.string("ai_chips.studio.card.gloss_label", localeCode: localeCode)): \(chip.nativeGloss)")
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .fill(palette.accentAiSoft.opacity(0.45))
                )
            }

            if !chip.preservedFacts.isEmpty {
                PlumeFlowLayout(horizontalSpacing: 4, verticalSpacing: 4) {
                    ForEach(chip.preservedFacts, id: \.self) { fact in
                        HStack(spacing: 3) {
                            Image(systemName: "pin.fill")
                                .font(.system(size: 8.5))
                                .foregroundStyle(palette.accentPrimary)
                            Text(fact)
                                .font(.system(size: 10, weight: .medium, design: .monospaced))
                                .foregroundStyle(palette.inkSecondary)
                        }
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(palette.surfaceSubtle))
                    }
                }
            }

            HStack(spacing: PlumeMetrics.space2) {
                Spacer(minLength: 0)

                PlumeSubtlePillButton(
                    title: QuickReplyAiChipsL10n.string("ai_chips.studio.card.expand", localeCode: localeCode),
                    systemImage: "arrow.up.left.and.arrow.down.right",
                    action: onExpand
                )

                PlumeSubtlePillButton(
                    title: QuickReplyAiChipsL10n.string("ai_chips.studio.card.insert", localeCode: localeCode),
                    systemImage: "arrow.turn.down.left",
                    prominentTint: palette.accentAi,
                    action: onInsert
                )
            }
        }
        .padding(PlumeMetrics.space3)
        .background(
            shape.fill(isHovering ? palette.surfaceCardElevated : palette.surfaceSubtle.opacity(0.42))
        )
        .overlay(
            shape.strokeBorder(
                isHovering ? palette.accentAi.opacity(0.32) : palette.borderSubtle,
                lineWidth: 1
            )
        )
        .onHover { hovering in
            withAnimation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion)) {
                isHovering = hovering
            }
        }
    }
}
