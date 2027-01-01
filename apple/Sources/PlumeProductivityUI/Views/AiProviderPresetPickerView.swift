import PlumeModels
import PlumeAppCore
import PlumeProductivityKit
import SwiftUI

package struct AiProviderPresetPickerView: View {
    @Binding package var baseUrl: String
    @Binding package var apiProtocol: OpenAiProtocol
    @Binding package var model: String
    package let hasStoredApiKey: Bool
    package let apiKeyInput: String
    package let localeCode: String
    package let onMutate: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var detectedPreset: AiProviderPreset? {
        AiProviderPresetEngine.detectPreset(forBaseUrl: baseUrl)
    }

    private var readiness: AiConfigReadiness {
        AiProviderPresetEngine.evaluateReadiness(
            baseUrl: baseUrl,
            model: model,
            hasStoredApiKey: hasStoredApiKey,
            apiKeyInput: apiKeyInput
        )
    }


    package init(
        baseUrl: Binding<String>,
        apiProtocol: Binding<OpenAiProtocol>,
        model: Binding<String>,
        hasStoredApiKey: Bool,
        apiKeyInput: String,
        localeCode: String,
        onMutate: @escaping () -> Void
    ) {
        self._baseUrl = baseUrl
        self._apiProtocol = apiProtocol
        self._model = model
        self.hasStoredApiKey = hasStoredApiKey
        self.apiKeyInput = apiKeyInput
        self.localeCode = localeCode
        self.onMutate = onMutate
    }
    private func t(_ key: String) -> String {
        AiProviderPresetL10n.string(key, localeCode: localeCode)
    }

    package var body: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
            headerRow
            presetChipStrip
            privacyBanner
            suggestedModelsRow
        }
    }

    private var headerRow: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Text(t("ai_preset.strip.title"))
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkSecondary)

            Spacer(minLength: PlumeMetrics.space2)

            readinessPill
        }
    }

    private var readinessPill: some View {
        let authLabel = readiness.privacyScope.allowsKeylessAuth
            ? t("ai_preset.readiness.auth_optional")
            : t("ai_preset.readiness.auth")
        let summaryColor = readiness.isReady ? palette.accentSuccess : palette.accentWarning
        let summaryBg = readiness.isReady ? palette.accentSuccessSoft : palette.accentWarningSoft

        return HStack(spacing: 8) {
            readinessDot(label: t("ai_preset.readiness.endpoint"), satisfied: readiness.endpointValid)
            readinessDot(label: authLabel, satisfied: readiness.authSatisfied)
            readinessDot(label: t("ai_preset.readiness.model"), satisfied: readiness.modelConfigured)

            Text(t(readiness.isReady ? "ai_preset.readiness.ready" : "ai_preset.readiness.incomplete"))
                .plumeFont(PlumeTypography.keycap)
                .foregroundStyle(summaryColor)
                .padding(.horizontal, 6)
                .padding(.vertical, 1.5)
                .background(summaryBg)
                .clipShape(Capsule())
        }
    }

    private func readinessDot(label: String, satisfied: Bool) -> some View {
        HStack(spacing: 3.5) {
            Circle()
                .fill(satisfied ? palette.accentSuccess : palette.inkTertiary.opacity(0.45))
                .frame(width: 5.5, height: 5.5)
            Text(label)
                .plumeFont(PlumeTypography.keycap)
                .foregroundStyle(satisfied ? palette.inkSecondary : palette.inkTertiary)
        }
    }

    private var presetChipStrip: some View {
        PresetFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
            ForEach(AiProviderPresetEngine.presets) { preset in
                PresetChipButton(
                    preset: preset,
                    isSelected: detectedPreset?.id == preset.id,
                    localeCode: localeCode
                ) {
                    applyPreset(preset)
                }
            }
        }
    }

    private var privacyBanner: some View {
        let scope = readiness.privacyScope
        let style = scopeStyle(for: scope)
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)

        return HStack(alignment: .top, spacing: PlumeMetrics.space2) {
            Image(systemName: scope.iconName)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(style.tint)
                .padding(.top, 1.5)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(scopeTitle(for: scope))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(style.tint)

                    if let preset = detectedPreset {
                        Text(t(preset.isLocal ? "ai_preset.badge.key_optional" : "ai_preset.badge.key_required"))
                            .plumeFont(PlumeTypography.keycap)
                            .foregroundStyle(preset.isLocal ? palette.accentSuccess : palette.inkSecondary)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(
                                Capsule().fill(preset.isLocal ? palette.accentSuccessSoft : palette.surfaceSubtle)
                            )
                    }
                }

                Text(scopeSubtitle(for: scope))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, PlumeMetrics.space2)
        .background(shape.fill(style.background))
        .overlay(shape.strokeBorder(style.border, lineWidth: 1))
        .animation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion), value: scope)
    }

    @ViewBuilder
    private var suggestedModelsRow: some View {
        if let preset = detectedPreset, !preset.suggestedModels.isEmpty {
            VStack(alignment: .leading, spacing: 5) {
                Text(AiProviderPresetL10n.format(
                    "ai_preset.models.matched_format",
                    localeCode: localeCode,
                    preset.localizedName(localeCode: localeCode)
                ))
                .plumeFont(PlumeTypography.keycap)
                .foregroundStyle(palette.inkTertiary)

                PresetFlowLayout(horizontalSpacing: 6, verticalSpacing: 5) {
                    ForEach(preset.suggestedModels, id: \.self) { candidate in
                        SuggestedModelChipButton(
                            modelId: candidate,
                            isSelected: model.trimmingCharacters(in: .whitespacesAndNewlines) == candidate
                        ) {
                            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                                model = candidate
                            }
                            onMutate()
                        }
                    }
                }
            }
        } else {
            Text(t("ai_preset.models.custom_hint"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func applyPreset(_ preset: AiProviderPreset) {
        let applied = AiProviderPresetEngine.applyPreset(preset, currentModel: model)
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            baseUrl = applied.baseUrl
            apiProtocol = applied.apiProtocol
            model = applied.model
        }
        onMutate()
    }

    private func scopeTitle(for scope: AiEndpointPrivacyScope) -> String {
        switch scope {
        case .localOnDevice: t("ai_preset.privacy.local.title")
        case .privateLan: t("ai_preset.privacy.lan.title")
        case .cloudHttps: t("ai_preset.privacy.cloud.title")
        case .insecureRemoteHttp: t("ai_preset.privacy.insecure_http.title")
        case .invalidOrEmpty: t("ai_preset.privacy.invalid.title")
        }
    }

    private func scopeSubtitle(for scope: AiEndpointPrivacyScope) -> String {
        let host = readiness.hostDisplay.isEmpty ? "—" : readiness.hostDisplay
        switch scope {
        case .localOnDevice:
            return AiProviderPresetL10n.format("ai_preset.privacy.local.subtitle", localeCode: localeCode, host)
        case .privateLan:
            return AiProviderPresetL10n.format("ai_preset.privacy.lan.subtitle", localeCode: localeCode, host)
        case .cloudHttps:
            return AiProviderPresetL10n.format("ai_preset.privacy.cloud.subtitle", localeCode: localeCode, host)
        case .insecureRemoteHttp:
            return AiProviderPresetL10n.format("ai_preset.privacy.insecure_http.subtitle", localeCode: localeCode, host)
        case .invalidOrEmpty:
            return t("ai_preset.privacy.invalid.subtitle")
        }
    }

    private func scopeStyle(for scope: AiEndpointPrivacyScope) -> (tint: Color, background: Color, border: Color) {
        switch scope {
        case .localOnDevice:
            (palette.accentSuccess, palette.accentSuccessSoft, palette.accentSuccess.opacity(0.28))
        case .privateLan:
            (palette.accentWarning, palette.accentWarningSoft, palette.accentWarning.opacity(0.28))
        case .cloudHttps:
            (palette.accentPrimary, palette.accentPrimarySoft, palette.accentPrimary.opacity(0.26))
        case .insecureRemoteHttp:
            (palette.accentDanger, palette.accentDangerSoft, palette.accentDanger.opacity(0.32))
        case .invalidOrEmpty:
            (palette.inkSecondary, palette.surfaceSubtle, palette.borderSubtle)
        }
    }
}

private struct PresetChipButton: View {
    let preset: AiProviderPreset
    let isSelected: Bool
    let localeCode: String
    let action: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered: Bool = false

    var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        let activeTint = preset.isLocal ? palette.accentSuccess : palette.accentPrimary
        let activeSoft = preset.isLocal ? palette.accentSuccessSoft : palette.accentPrimarySoft
        let bg = isSelected ? activeSoft : (isHovered ? palette.surfaceHover : palette.surfaceSubtle)
        let border = isSelected
            ? activeTint.opacity(palette.isDark ? 0.72 : 0.55)
            : (isHovered ? palette.borderStrong : palette.borderSubtle)

        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: preset.iconName)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(isSelected ? activeTint : palette.inkSecondary)

                Text(preset.localizedName(localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(isSelected ? .semibold : .medium)
                    .foregroundStyle(isSelected ? palette.inkPrimary : palette.inkSecondary)

                if preset.isLocal {
                    Text(AiProviderPresetL10n.string("ai_preset.badge.local", localeCode: localeCode))
                        .plumeFont(PlumeTypography.keycap)
                        .foregroundStyle(palette.accentSuccess)
                        .padding(.horizontal, 4.5)
                        .padding(.vertical, 0.5)
                        .background(Capsule().fill(palette.accentSuccessSoft))
                }
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(shape.fill(bg))
            .overlay(shape.strokeBorder(border, lineWidth: isSelected ? 1.25 : 1))
            .contentShape(shape)
            .animation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion), value: isHovered)
            .animation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion), value: isSelected)
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
        .focusEffectDisabled()
        .accessibilityLabel(
            AiProviderPresetL10n.format(
                "ai_preset.a11y.preset_button",
                localeCode: localeCode,
                preset.localizedName(localeCode: localeCode)
            )
        )
        .onHover { isHovered = $0 }
    }
}

private struct SuggestedModelChipButton: View {
    let modelId: String
    let isSelected: Bool
    let action: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered: Bool = false

    var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1)
        let bg = isSelected
            ? palette.accentPrimarySoft
            : (isHovered ? palette.surfaceHover : palette.surfaceSubtle)
        let border = isSelected
            ? palette.accentPrimary.opacity(0.45)
            : (isHovered ? palette.borderStrong : palette.borderSubtle)

        Button(action: action) {
            HStack(spacing: 4) {
                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(palette.accentPrimary)
                }
                Text(modelId)
                    .plumeFont(PlumeTypography.keycap)
                    .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkSecondary)
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(shape.fill(bg))
            .overlay(shape.strokeBorder(border, lineWidth: 1))
            .contentShape(shape)
            .animation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion), value: isHovered)
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
        .focusEffectDisabled()
        .onHover { isHovered = $0 }
    }
}

private struct PresetFlowLayout: Layout {
    let horizontalSpacing: CGFloat
    let verticalSpacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var rowWidth: CGFloat = 0
        var rowHeight: CGFloat = 0
        var totalHeight: CGFloat = 0
        var maxRowWidth: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if rowWidth > 0 && rowWidth + horizontalSpacing + size.width > maxWidth {
                maxRowWidth = max(maxRowWidth, rowWidth)
                totalHeight += rowHeight + verticalSpacing
                rowWidth = size.width
                rowHeight = size.height
            } else {
                rowWidth = rowWidth > 0 ? rowWidth + horizontalSpacing + size.width : size.width
                rowHeight = max(rowHeight, size.height)
            }
        }
        maxRowWidth = max(maxRowWidth, rowWidth)
        totalHeight += rowHeight
        return CGSize(width: proposal.width ?? maxRowWidth, height: totalHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > bounds.minX && x + size.width > bounds.maxX {
                x = bounds.minX
                y += rowHeight + verticalSpacing
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + horizontalSpacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
