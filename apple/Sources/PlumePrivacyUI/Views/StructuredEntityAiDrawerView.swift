import PlumeAppCore
import PlumeModels
import PlumePrivacyKit
import SwiftUI

/// Compact inline Atelier drawer embedded inside `StructuredEntityCardView` for
/// bilingual clause decoding, hidden deadline alerts, and Fact-Guard verification.
package struct StructuredEntityAiDrawerView: View {
    package let entity: StructuredEntity
    package let decode: StructuredEntityAiDecodeResult?
    package let isLoading: Bool
    package let errorMessage: String?
    package let isAiEnabled: Bool
    package let isDemoActive: Bool
    package let localeCode: String

    @Binding package var targetLanguage: StructuredEntityAiLanguage
    @Binding package var showSecondaryBilingual: Bool

    package let onRefresh: () -> Void
    package let onCopyMarkdown: () -> Void
    package let onCopyFieldValue: (String, String) -> Void
    package let onOpenStudio: () -> Void
    package let onOpenAiSettings: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    package init(
        entity: StructuredEntity,
        decode: StructuredEntityAiDecodeResult?,
        isLoading: Bool,
        errorMessage: String?,
        isAiEnabled: Bool,
        isDemoActive: Bool,
        localeCode: String,
        targetLanguage: Binding<StructuredEntityAiLanguage>,
        showSecondaryBilingual: Binding<Bool>,
        onRefresh: @escaping () -> Void,
        onCopyMarkdown: @escaping () -> Void,
        onCopyFieldValue: @escaping (String, String) -> Void,
        onOpenStudio: @escaping () -> Void,
        onOpenAiSettings: @escaping () -> Void
    ) {
        self.entity = entity
        self.decode = decode
        self.isLoading = isLoading
        self.errorMessage = errorMessage
        self.isAiEnabled = isAiEnabled
        self.isDemoActive = isDemoActive
        self.localeCode = localeCode
        self._targetLanguage = targetLanguage
        self._showSecondaryBilingual = showSecondaryBilingual
        self.onRefresh = onRefresh
        self.onCopyMarkdown = onCopyMarkdown
        self.onCopyFieldValue = onCopyFieldValue
        self.onOpenStudio = onOpenStudio
        self.onOpenAiSettings = onOpenAiSettings
    }

    package var body: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            topControlsBar

            if !isAiEnabled && !isDemoActive {
                disabledHintBanner
            }

            if let errorMessage, !errorMessage.isEmpty {
                errorBanner(errorMessage)
            }

            if isLoading && decode == nil {
                loadingBanner
            } else if let decode {
                summarySection(decode)
                fieldsSection(decode)
                if !decode.catches.isEmpty {
                    catchesSection(decode.catches)
                }
                factGuardBar(decode.factGuard)
            }
        }
        .padding(10)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                .fill(palette.surfaceSubtle.opacity(palette.isDark ? 0.65 : 0.85))
        )
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.30 : 0.20), lineWidth: 1)
        )
    }

    // MARK: - Controls Bar

    private var topControlsBar: some View {
        PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
            HStack(spacing: 5) {
                Image(systemName: "sparkles")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
                Text(l("entity_ai.drawer.title"))
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
            }
            .fixedSize(horizontal: true, vertical: false)

            if let decode {
                riskBadge(decode.riskLevel)
                sourceBadge(decode.sourceKind)
            }

            languagePickerMenu
            bilingualTogglePill

            PlumeSubtlePillButton(
                title: l("entity_ai.drawer.refresh"),
                systemImage: "arrow.clockwise",
                horizontalPadding: 7,
                isLoading: isLoading
            ) {
                onRefresh()
            }
            .fixedSize(horizontal: true, vertical: false)

            PlumeSubtlePillButton(
                title: l("entity_ai.drawer.copy_md"),
                systemImage: "doc.on.doc",
                horizontalPadding: 7,
                isDisabled: decode == nil
            ) {
                onCopyMarkdown()
            }
            .fixedSize(horizontal: true, vertical: false)

            PlumeSubtlePillButton(
                title: l("entity_ai.drawer.open_studio"),
                systemImage: "arrow.up.right.square",
                prominentTint: palette.accentAi,
                horizontalPadding: 8
            ) {
                onOpenStudio()
            }
            .fixedSize(horizontal: true, vertical: false)
        }
    }

    private var languagePickerMenu: some View {
        Menu {
            ForEach(StructuredEntityAiLanguage.allCases) { lang in
                Button {
                    targetLanguage = lang
                } label: {
                    if targetLanguage == lang {
                        Label("\(lang.flagBadge) · \(lang.nativeName)", systemImage: "checkmark")
                    } else {
                        Text("\(lang.flagBadge) · \(lang.nativeName)")
                    }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "globe")
                    .font(.system(size: 10, weight: .semibold))
                Text(targetLanguage.nativeName)
                    .font(.system(size: 10.5, weight: .medium))
                    .lineLimit(1)
            }
            .foregroundStyle(palette.inkPrimary)
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
        .menuStyle(.borderlessButton)
        .fixedSize(horizontal: true, vertical: false)
    }

    private var bilingualTogglePill: some View {
        Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                showSecondaryBilingual.toggle()
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "text.alignleft")
                    .font(.system(size: 9.5, weight: .semibold))
                Text(l("entity_ai.drawer.bilingual_toggle"))
                    .font(.system(size: 10.5, weight: .semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(showSecondaryBilingual ? palette.accentAi : palette.inkSecondary)
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(showSecondaryBilingual ? palette.accentAiSoft : palette.surfaceCard)
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .strokeBorder(showSecondaryBilingual ? palette.accentAi.opacity(0.35) : palette.borderSubtle, lineWidth: 1)
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
    }

    // MARK: - Banners

    private var disabledHintBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "cpu")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(palette.accentAi)
            Text(l("entity_ai.drawer.disabled_hint"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            Button {
                onOpenAiSettings()
            } label: {
                Text(l("entity_ai.drawer.open_settings"))
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(palette.accentWarning)
            Text(message)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(2)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentWarningSoft))
    }

    private var loadingBanner: some View {
        HStack(spacing: 8) {
            ProgressView()
                .controlSize(.small)
            Text(l("entity_ai.drawer.loading"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
        }
        .padding(.vertical, 6)
    }

    // MARK: - Decoded Content Sections

    private func summarySection(_ decode: StructuredEntityAiDecodeResult) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(l("entity_ai.drawer.summary_heading"))
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(palette.inkTertiary)

            Text(decode.summaryPrimary)
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)

            if showSecondaryBilingual && !decode.summarySecondary.isEmpty && decode.summarySecondary != decode.summaryPrimary {
                Text(decode.summarySecondary)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func fieldsSection(_ decode: StructuredEntityAiDecodeResult) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(l("entity_ai.drawer.fields_heading"))
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(palette.inkTertiary)

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 185), spacing: 6)], alignment: .leading, spacing: 6) {
                ForEach(decode.fields) { field in
                    fieldTile(field)
                }
            }
        }
    }

    private func fieldTile(_ field: StructuredEntityBilingualField) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Text(field.translatedLabel)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(palette.inkTertiary)
                    .lineLimit(1)
                if field.isLockedFact {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 8.5, weight: .semibold))
                        .foregroundStyle(palette.accentSuccess)
                }
                Spacer(minLength: 2)
                Button {
                    onCopyFieldValue("\(entity.id):ai:\(field.id)", field.translatedValue)
                } label: {
                    Image(systemName: "doc.on.doc")
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(palette.inkTertiary)
                }
                .buttonStyle(.plain)
            }

            Text(field.translatedValue)
                .font(
                    field.isMonospaced
                        ? .system(size: 11.5, weight: .semibold, design: .monospaced)
                        : .system(size: 11.5, weight: .semibold, design: .default)
                )
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)
                .truncationMode(.middle)
                .textSelection(.enabled)

            if showSecondaryBilingual && field.secondaryValue != field.translatedValue {
                Text("\(field.originalLabel): \(field.secondaryValue)")
                    .font(.system(size: 10, weight: .regular))
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func catchesSection(_ catches: [StructuredEntityCatchItem]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(l("entity_ai.drawer.catches_heading"))
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(palette.inkTertiary)

            ForEach(catches) { item in
                let colors = riskColors(item.severity)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        Image(systemName: item.severity.systemImage)
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(colors.fg)
                        Text(item.titlePrimary)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(palette.inkPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(item.detailPrimary)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if showSecondaryBilingual && !item.detailSecondary.isEmpty && item.detailSecondary != item.detailPrimary {
                        Text(item.detailSecondary)
                            .font(.system(size: 10.5, weight: .regular))
                            .foregroundStyle(palette.inkTertiary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(colors.bg))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(colors.fg.opacity(0.24), lineWidth: 1))
            }
        }
    }

    private func factGuardBar(_ report: StructuredEntityFactGuardReport) -> some View {
        let fg = report.isAllPreserved ? palette.accentSuccess : palette.accentWarning
        let text = report.isAllPreserved
            ? lf("entity_ai.drawer.fact_guard_ok", Int64(report.matchedCount), Int64(report.totalCount))
            : lf("entity_ai.drawer.fact_guard_warn", Int64(report.matchedCount), Int64(report.totalCount), Int64(report.missingFacts.count))
        return HStack(spacing: 6) {
            Image(systemName: report.isAllPreserved ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(fg)
            Text(text)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(fg.opacity(0.28), lineWidth: 1))
    }

    // MARK: - Helpers

    private func riskBadge(_ level: StructuredEntityRiskLevel) -> some View {
        let c = riskColors(level)
        return HStack(spacing: 3.5) {
            Image(systemName: level.systemImage)
                .font(.system(size: 9.5, weight: .semibold))
            Text(level.localizedTitle(localeCode: localeCode))
                .font(.system(size: 10, weight: .semibold))
                .lineLimit(1)
        }
        .foregroundStyle(c.fg)
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(Capsule().fill(c.bg))
        .fixedSize(horizontal: true, vertical: false)
    }

    private func sourceBadge(_ source: StructuredEntityAiSourceKind) -> some View {
        let fg: Color = switch source {
        case .liveAi: palette.accentSuccess
        case .cached: palette.accentPrimary
        case .demoFixture: palette.accentAi
        case .heuristic: palette.inkSecondary
        }
        let bg: Color = switch source {
        case .liveAi: palette.accentSuccessSoft
        case .cached: palette.accentPrimarySoft
        case .demoFixture: palette.accentAiSoft
        case .heuristic: palette.surfaceCard
        }
        return Text(source.localizedBadge(localeCode: localeCode))
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(fg)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(Capsule().fill(bg))
            .fixedSize(horizontal: true, vertical: false)
    }

    private func riskColors(_ level: StructuredEntityRiskLevel) -> (fg: Color, bg: Color) {
        switch level {
        case .clear: return (palette.accentSuccess, palette.accentSuccessSoft)
        case .attention: return (palette.accentWarning, palette.accentWarningSoft)
        case .urgent: return (palette.accentDanger, palette.accentDangerSoft)
        }
    }

    private func l(_ key: String) -> String {
        StructuredEntityAiL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        let template = StructuredEntityAiL10n.string(key, localeCode: localeCode)
        return String(
            format: template,
            locale: Locale(identifier: StructuredEntityAiL10n.resolvedLocaleCode(from: localeCode)),
            arguments: args
        )
    }
}
