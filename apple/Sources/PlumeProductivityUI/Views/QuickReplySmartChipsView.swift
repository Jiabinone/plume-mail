import PlumeAppCore
import PlumeModels
import PlumeProductivityKit
import SwiftUI

/// Renders zero-latency deterministic smart reply chips immediately, upgrading smoothly to
/// 4 context-aware bilingual AI chips when generated, with a trailing Intent Studio trigger pill.
package struct QuickReplySmartChipsView: View {
    package let chips: [SmartReplyChip]
    package let localeCode: String
    package let aiChips: [QuickReplyAiChip]
    package let aiTargetLanguage: TranslationTargetLanguage?
    package let isLoadingAi: Bool
    package let isStudioPresented: Binding<Bool>?
    package let onSelect: (SmartReplyChip) -> Void
    package let onSelectAiChip: ((QuickReplyAiChip) -> Void)?
    package let onTriggerAiChips: (() -> Void)?
    package let studioPopoverContent: (() -> AnyView)?

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    package init(
        chips: [SmartReplyChip],
        localeCode: String,
        onSelect: @escaping (SmartReplyChip) -> Void
    ) {
        self.chips = chips
        self.localeCode = localeCode
        self.aiChips = []
        self.aiTargetLanguage = nil
        self.isLoadingAi = false
        self.isStudioPresented = nil
        self.onSelect = onSelect
        self.onSelectAiChip = nil
        self.onTriggerAiChips = nil
        self.studioPopoverContent = nil
    }

    package init(
        chips: [SmartReplyChip],
        localeCode: String,
        aiChips: [QuickReplyAiChip],
        aiTargetLanguage: TranslationTargetLanguage?,
        isLoadingAi: Bool = false,
        isStudioPresented: Binding<Bool>? = nil,
        onSelect: @escaping (SmartReplyChip) -> Void,
        onSelectAiChip: ((QuickReplyAiChip) -> Void)? = nil,
        onTriggerAiChips: (() -> Void)? = nil,
        studioPopoverContent: (() -> AnyView)? = nil
    ) {
        self.chips = chips
        self.localeCode = localeCode
        self.aiChips = aiChips
        self.aiTargetLanguage = aiTargetLanguage
        self.isLoadingAi = isLoadingAi
        self.isStudioPresented = isStudioPresented
        self.onSelect = onSelect
        self.onSelectAiChip = onSelectAiChip
        self.onTriggerAiChips = onTriggerAiChips
        self.studioPopoverContent = studioPopoverContent
    }

    private var uiLanguage: TranslationTargetLanguage {
        localeCode.lowercased().hasPrefix("zh") ? .zhHans : .en
    }

    private var showCrossLangBadge: Bool {
        guard let aiTargetLanguage else { return false }
        return aiTargetLanguage != uiLanguage
    }

    private var popoverBinding: Binding<Bool> {
        isStudioPresented ?? .constant(false)
    }

    package var body: some View {
        PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 4) {
            if !aiChips.isEmpty, let onSelectAiChip {
                ForEach(aiChips) { aiChip in
                    AiSmartReplyChipPill(
                        chip: aiChip,
                        targetLanguage: aiTargetLanguage,
                        showTargetBadge: showCrossLangBadge,
                        localeCode: localeCode,
                        palette: palette,
                        reduceMotion: reduceMotion
                    ) {
                        onSelectAiChip(aiChip)
                    }
                }
            } else {
                ForEach(chips) { chip in
                    SmartReplyChipPill(
                        chip: chip,
                        localeCode: localeCode,
                        palette: palette,
                        reduceMotion: reduceMotion
                    ) {
                        onSelect(chip)
                    }
                }
            }

            if let onTriggerAiChips {
                aiStudioTriggerButton(action: onTriggerAiChips)
            }
        }
        .padding(.vertical, 1)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(
            SmartReplyChipsL10n.string(
                "quick_reply.smart_chips.accessibility_group",
                localeCode: localeCode
            )
        )
    }

    @ViewBuilder
    private func aiStudioTriggerButton(action: @escaping () -> Void) -> some View {
        let baseButton = AiStudioTriggerPill(
            hasAiChips: !aiChips.isEmpty,
            isLoading: isLoadingAi,
            isStudioOpen: isStudioPresented?.wrappedValue ?? false,
            localeCode: localeCode,
            palette: palette,
            reduceMotion: reduceMotion,
            action: action
        )

        if isStudioPresented != nil, let studioPopoverContent {
            baseButton.popover(isPresented: popoverBinding, arrowEdge: .top) {
                studioPopoverContent()
            }
        } else {
            baseButton
        }
    }
}

// MARK: - Deterministic Chip Pill

private struct SmartReplyChipPill: View {
    let chip: SmartReplyChip
    let localeCode: String
    let palette: PlumePalette
    let reduceMotion: Bool
    let action: () -> Void

    @State private var isHovering: Bool = false

    var body: some View {
        let shape = Capsule()
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: chip.icon)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(isHovering ? palette.accentPrimary : palette.inkSecondary)

                Text(chip.label)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(isHovering ? palette.inkPrimary : palette.inkSecondary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(
                shape.fill(isHovering ? palette.accentPrimarySoft : palette.surfaceSubtle)
            )
            .overlay(
                shape.strokeBorder(
                    isHovering
                        ? palette.accentPrimary.opacity(palette.increasedContrast ? 0.55 : 0.30)
                        : palette.borderSubtle,
                    lineWidth: 1
                )
            )
            .contentShape(shape)
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
        .focusEffectDisabled()
        .onHover { hovering in
            withAnimation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion)) {
                isHovering = hovering
            }
        }
        .help(chip.body)
        .accessibilityLabel("\(chip.label): \(chip.body)")
        .accessibilityHint(
            SmartReplyChipsL10n.string(
                "quick_reply.smart_chips.insert_hint",
                localeCode: localeCode
            )
        )
    }
}

// MARK: - AI Bilingual Chip Pill

private struct AiSmartReplyChipPill: View {
    let chip: QuickReplyAiChip
    let targetLanguage: TranslationTargetLanguage?
    let showTargetBadge: Bool
    let localeCode: String
    let palette: PlumePalette
    let reduceMotion: Bool
    let action: () -> Void

    @State private var isHovering: Bool = false

    private var helpPreview: String {
        if chip.nativeGloss.isEmpty {
            return chip.replyBody
        }
        let glossPrefix = QuickReplyAiChipsL10n.string("ai_chips.strip.gloss_prefix", localeCode: localeCode)
        return "\(chip.replyBody)\n\n\(glossPrefix) \(chip.nativeGloss)"
    }

    private var shortLangTag: String {
        guard let targetLanguage else { return "" }
        switch targetLanguage {
        case .zhHans: return "ZH"
        case .en: return "EN"
        case .ja: return "JA"
        case .ko: return "KO"
        case .fr: return "FR"
        case .de: return "DE"
        case .es: return "ES"
        }
    }

    var body: some View {
        let shape = Capsule()
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: chip.icon)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(palette.accentAi)

                Text(chip.label)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(isHovering ? palette.inkPrimary : palette.inkSecondary)
                    .lineLimit(1)

                if showTargetBadge, !shortLangTag.isEmpty {
                    Text(shortLangTag)
                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(palette.accentAi)
                        .padding(.horizontal, 4.5)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(palette.accentAiSoft))
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(
                shape.fill(isHovering ? palette.accentAiSoft : palette.surfaceSubtle)
            )
            .overlay(
                shape.strokeBorder(
                    isHovering
                        ? palette.accentAi.opacity(palette.increasedContrast ? 0.65 : 0.40)
                        : palette.accentAi.opacity(0.20),
                    lineWidth: 1
                )
            )
            .contentShape(shape)
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
        .focusEffectDisabled()
        .onHover { hovering in
            withAnimation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion)) {
                isHovering = hovering
            }
        }
        .help(helpPreview)
        .accessibilityLabel(
            QuickReplyAiChipsL10n.format(
                "ai_chips.strip.accessibility_chip",
                localeCode: localeCode,
                chip.label,
                targetLanguage?.nativeName ?? ""
            )
        )
        .accessibilityHint(
            SmartReplyChipsL10n.string(
                "quick_reply.smart_chips.insert_hint",
                localeCode: localeCode
            )
        )
    }
}

// MARK: - Trailing AI Studio Trigger Pill

private struct AiStudioTriggerPill: View {
    let hasAiChips: Bool
    let isLoading: Bool
    let isStudioOpen: Bool
    let localeCode: String
    let palette: PlumePalette
    let reduceMotion: Bool
    let action: () -> Void

    @State private var isHovering: Bool = false

    private var titleText: String {
        if isLoading {
            return QuickReplyAiChipsL10n.string("ai_chips.trigger.loading", localeCode: localeCode)
        }
        let key = hasAiChips ? "ai_chips.trigger.studio_open" : "ai_chips.trigger.label"
        return QuickReplyAiChipsL10n.string(key, localeCode: localeCode)
    }

    var body: some View {
        let shape = Capsule()
        let active = isStudioOpen || isHovering || hasAiChips
        Button(action: action) {
            HStack(spacing: 4) {
                if isLoading {
                    ProgressView()
                        .controlSize(.mini)
                        .scaleEffect(0.68)
                        .frame(width: 11, height: 11)
                } else {
                    Image(systemName: "sparkles")
                        .font(.system(size: 10.5, weight: .semibold))
                }

                Text(titleText)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .lineLimit(1)
            }
            .foregroundStyle(palette.accentAi)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(
                shape.fill(active ? palette.accentAiSoft : palette.accentAiSoft.opacity(0.65))
            )
            .overlay(
                shape.strokeBorder(
                    palette.accentAi.opacity(isStudioOpen ? 0.55 : (isHovering ? 0.42 : 0.24)),
                    lineWidth: 1
                )
            )
            .contentShape(shape)
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
        .focusEffectDisabled()
        .onHover { hovering in
            withAnimation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion)) {
                isHovering = hovering
            }
        }
        .help(QuickReplyAiChipsL10n.string("ai_chips.trigger.help", localeCode: localeCode))
    }
}
