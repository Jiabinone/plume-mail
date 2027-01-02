import AppKit
import PlumeAppCore
import PlumeComposeKit
import PlumeModels
import SwiftUI

/// Atelier modal studio for configuring target output language & polish constraints,
/// comparing 3 AI tone variants side-by-side with word-level Diff, Fact-Guard,
/// native bilingual back-gloss, and selective Subject/Body apply.
package struct ComposePolishAiStudioSheetView: View {
    package let localeCode: String
    package let originalSubject: String
    package let originalEditableBody: String
    package let hasSignature: Bool
    package let isDemoMode: Bool
    package let isAiEnabled: Bool
    package let isLocalEndpoint: Bool
    package let endpointHost: String
    package let isCloudBlockedByPrivacy: Bool
    package let glossaryCount: Int
    @Binding package var targetMode: ComposePolishTargetMode
    @Binding package var selectedConstraints: Set<ComposePolishConstraint>
    @Binding package var customInstruction: String
    @Binding package var includeSubject: Bool
    package let isGenerating: Bool
    package let errorMessage: String?
    package let result: ComposePolishStudioResult?
    package let copiedVariantId: String?
    package let onGenerate: () -> Void
    package let onApplyVariant: (ComposePolishVariant, ComposePolishApplyScope) -> Void
    package let onCopyVariant: (ComposePolishVariant) -> Void
    package let onLoadDemoSample: (() -> Void)?
    package let onOpenAiSettings: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var selectedVariantKind: ComposePolishVariantKind = .executiveConcise
    @State private var detailDiffMode: ComposePolishInlineDisplayMode = .diff

    package init(
        localeCode: String,
        originalSubject: String,
        originalEditableBody: String,
        hasSignature: Bool,
        isDemoMode: Bool,
        isAiEnabled: Bool,
        isLocalEndpoint: Bool,
        endpointHost: String,
        isCloudBlockedByPrivacy: Bool,
        glossaryCount: Int,
        targetMode: Binding<ComposePolishTargetMode>,
        selectedConstraints: Binding<Set<ComposePolishConstraint>>,
        customInstruction: Binding<String>,
        includeSubject: Binding<Bool>,
        isGenerating: Bool,
        errorMessage: String?,
        result: ComposePolishStudioResult?,
        copiedVariantId: String?,
        onGenerate: @escaping () -> Void,
        onApplyVariant: @escaping (ComposePolishVariant, ComposePolishApplyScope) -> Void,
        onCopyVariant: @escaping (ComposePolishVariant) -> Void,
        onLoadDemoSample: (() -> Void)? = nil,
        onOpenAiSettings: @escaping () -> Void
    ) {
        self.localeCode = localeCode
        self.originalSubject = originalSubject
        self.originalEditableBody = originalEditableBody
        self.hasSignature = hasSignature
        self.isDemoMode = isDemoMode
        self.isAiEnabled = isAiEnabled
        self.isLocalEndpoint = isLocalEndpoint
        self.endpointHost = endpointHost
        self.isCloudBlockedByPrivacy = isCloudBlockedByPrivacy
        self.glossaryCount = glossaryCount
        self._targetMode = targetMode
        self._selectedConstraints = selectedConstraints
        self._customInstruction = customInstruction
        self._includeSubject = includeSubject
        self.isGenerating = isGenerating
        self.errorMessage = errorMessage
        self.result = result
        self.copiedVariantId = copiedVariantId
        self.onGenerate = onGenerate
        self.onApplyVariant = onApplyVariant
        self.onCopyVariant = onCopyVariant
        self.onLoadDemoSample = onLoadDemoSample
        self.onOpenAiSettings = onOpenAiSettings
    }

    private var hasDraftContent: Bool {
        !originalSubject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !originalEditableBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var activeVariant: ComposePolishVariant? {
        guard let variants = result?.variants, !variants.isEmpty else { return nil }
        return variants.first(where: { $0.kind == selectedVariantKind }) ?? variants.first
    }

    private var effectiveOriginalSubject: String {
        if hasDraftContent {
            return originalSubject
        }
        return isDemoMode ? ComposePolishAiEngine.sampleDemoDraft(localeCode: localeCode).subject : originalSubject
    }

    private var effectiveOriginalBody: String {
        if hasDraftContent {
            return originalEditableBody
        }
        return isDemoMode ? ComposePolishAiEngine.sampleDemoDraft(localeCode: localeCode).body : originalEditableBody
    }

    private func l(_ key: String) -> String {
        ComposePolishAiL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        ComposePolishAiL10n.formatArgs(key, localeCode: localeCode, arguments: args)
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)
            controlsBar
            Divider().overlay(palette.borderSubtle)

            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    statusBanners

                    if !hasDraftContent && !isDemoMode && result == nil {
                        emptyDraftCard
                    } else if isGenerating && result == nil {
                        loadingCard
                    } else if let result, !result.variants.isEmpty {
                        sideBySideVariantCards(result.variants)
                        if let variant = activeVariant {
                            selectedVariantDetailCard(variant)
                        }
                    }
                }
                .padding(PlumeMetrics.space4)
            }
            .background(palette.canvasDetail)

            SettingsFooterBar {
                footerContent
            }
        }
        .frame(minWidth: 740, idealWidth: 820, minHeight: 560, idealHeight: 640)
        .background(palette.canvasDetail)
        .onAppear { if result == nil && (hasDraftContent || isDemoMode) { onGenerate() } }
        .onChange(of: targetMode) { _, _ in if hasDraftContent || isDemoMode { onGenerate() } }
    }

    // MARK: - Header & Configuration Controls

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space2 + 2) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.24), lineWidth: 1)
                Image(systemName: "sparkles").font(.system(size: 13.5, weight: .semibold)).foregroundStyle(palette.accentAi)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(l("polish_studio.sheet.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary).lineLimit(1)
                Text(l("polish_studio.sheet.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }
            Spacer(minLength: PlumeMetrics.space2)

            if glossaryCount > 0 {
                HStack(spacing: 4) {
                    Image(systemName: "lock.doc").font(.system(size: 10, weight: .semibold))
                    Text(lf("polish_studio.badge.glossary_locked", Int64(glossaryCount)))
                }
                .plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.accentPrimary)
                .padding(.horizontal, 8).padding(.vertical, 3).background(Capsule().fill(palette.accentPrimarySoft))
            }

            sourceModeBadge
            Button(l("polish_studio.sheet.close")) { dismiss() }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true)).focusEffectDisabled()
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space3).background(palette.canvasList)
    }

    @ViewBuilder
    private var sourceModeBadge: some View {
        let isDemoBadge = result?.isDemoFallback == true || (!isAiEnabled && isDemoMode) || isCloudBlockedByPrivacy
        if isDemoBadge {
            badgePill(l("polish_studio.badge.demo"), systemImage: "wand.and.stars", fg: palette.accentAi, bg: palette.accentAiSoft)
        } else if isLocalEndpoint {
            let host = endpointHost.isEmpty ? "Local" : endpointHost
            badgePill(lf("polish_studio.badge.local_ai", host), systemImage: "desktopcomputer", fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
        } else {
            let host = endpointHost.isEmpty ? "Cloud" : endpointHost
            badgePill(lf("polish_studio.badge.cloud_ai", host), systemImage: "cloud", fg: palette.accentWarning, bg: palette.accentWarningSoft)
        }
    }

    private func badgePill(_ text: String, systemImage: String, fg: Color, bg: Color) -> some View {
        Label(text, systemImage: systemImage)
            .plumeFont(PlumeTypography.timestamp).fontWeight(.semibold)
            .foregroundStyle(fg).padding(.horizontal, 8).padding(.vertical, 3).background(Capsule().fill(bg))
    }

    private var controlsBar: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: PlumeMetrics.space2 + 2) {
                HStack(spacing: 6) {
                    Text(l("polish_studio.target.label"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)

                    Menu {
                        Button {
                            targetMode = .keepOriginal
                        } label: {
                            if targetMode == .keepOriginal {
                                Label(l("polish_studio.target.keep_original"), systemImage: "checkmark")
                            } else {
                                Text(l("polish_studio.target.keep_original"))
                            }
                        }

                        Divider()

                        ForEach(TranslationTargetLanguage.allCases) { lang in
                            Button {
                                targetMode = .translateTo(lang)
                            } label: {
                                if targetMode == .translateTo(lang) {
                                    Label(lang.nativeName, systemImage: "checkmark")
                                } else {
                                    Text(lang.nativeName)
                                }
                            }
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: targetMode.isCrossLanguage ? "globe" : "textformat")
                                .font(.system(size: 11, weight: .semibold))
                            Text(targetMode.localizedTitle(localeCode: localeCode))
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(.semibold)
                            Image(systemName: "chevron.down")
                                .font(.system(size: 8.5, weight: .semibold))
                                .foregroundStyle(palette.inkTertiary)
                        }
                        .foregroundStyle(targetMode.isCrossLanguage ? palette.accentPrimary : palette.inkPrimary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                .fill(targetMode.isCrossLanguage ? palette.accentPrimarySoft : palette.surfaceSubtle)
                        )
                        .overlay(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                .strokeBorder(
                                    targetMode.isCrossLanguage ? palette.accentPrimary.opacity(0.30) : palette.borderSubtle,
                                    lineWidth: 1
                                )
                        )
                    }
                    .menuStyle(.button)
                    .buttonStyle(.plain)
                    .menuIndicator(.hidden)
                    .focusEffectDisabled()
                }

                Toggle(l("polish_studio.sheet.include_subject"), isOn: $includeSubject)
                    .toggleStyle(.checkbox)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)

                Spacer(minLength: PlumeMetrics.space2)

                if let result, result.elapsedMs > 0 {
                    Text(lf("polish_studio.sheet.elapsed_ms", Int64(result.elapsedMs)))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                }

                Button {
                    onGenerate()
                } label: {
                    HStack(spacing: 5) {
                        if isGenerating {
                            ProgressView()
                                .controlSize(.mini)
                                .scaleEffect(0.75)
                        } else {
                            Image(systemName: result == nil ? "sparkles" : "arrow.clockwise")
                                .font(.system(size: 11, weight: .semibold))
                        }
                        Text(
                            isGenerating
                                ? l("polish_studio.sheet.generating")
                                : (result == nil ? l("polish_studio.sheet.generate") : l("polish_studio.sheet.regenerate"))
                        )
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .disabled(isGenerating || (!hasDraftContent && !isDemoMode))
                .focusEffectDisabled()
            }

            PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                ForEach(ComposePolishConstraint.allCases) { constraint in
                    let isSelected = selectedConstraints.contains(constraint)
                    Button {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                            if isSelected {
                                selectedConstraints.remove(constraint)
                            } else {
                                selectedConstraints.insert(constraint)
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: constraint.sfSymbol)
                                .font(.system(size: 10, weight: .semibold))
                            Text(constraint.localizedTitle(localeCode: localeCode))
                                .plumeFont(PlumeTypography.timestamp)
                                .fontWeight(isSelected ? .semibold : .medium)
                        }
                        .foregroundStyle(isSelected ? palette.accentAi : palette.inkSecondary)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(
                            Capsule().fill(isSelected ? palette.accentAiSoft : palette.surfaceSubtle)
                        )
                        .overlay(
                            Capsule().strokeBorder(
                                isSelected ? palette.accentAi.opacity(0.36) : palette.borderSubtle,
                                lineWidth: 1
                            )
                        )
                    }
                    .buttonStyle(PlumePressButtonStyle())
                    .focusEffectDisabled()
                }
            }

            TextField(l("polish_studio.sheet.custom_placeholder"), text: $customInstruction)
                .textFieldStyle(.plain)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkPrimary)
                .onSubmit {
                    if !isGenerating && (hasDraftContent || isDemoMode) {
                        onGenerate()
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .fill(palette.surfaceCard)
                )
                .overlay(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .strokeBorder(palette.borderSubtle, lineWidth: 1)
                )
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.canvasList.opacity(0.65))
    }

    // MARK: - Banners & Empty/Loading States

    @ViewBuilder
    private var statusBanners: some View {
        if isCloudBlockedByPrivacy {
            bannerCard(
                icon: "lock.shield.fill",
                tint: palette.accentWarning,
                bg: palette.accentWarningSoft,
                title: l("polish_studio.banner.privacy_title"),
                subtitle: l("polish_studio.banner.privacy_subtitle"),
                actionTitle: l("polish_studio.banner.open_settings"),
                action: onOpenAiSettings
            )
        } else if !isAiEnabled && !isDemoMode {
            bannerCard(
                icon: "cpu",
                tint: palette.accentPrimary,
                bg: palette.accentPrimarySoft,
                title: l("polish_studio.banner.disabled_title"),
                subtitle: l("polish_studio.banner.disabled_subtitle"),
                actionTitle: l("polish_studio.banner.open_settings"),
                action: onOpenAiSettings
            )
        }

        if let errorMessage {
            bannerCard(
                icon: "exclamationmark.triangle.fill",
                tint: palette.accentDanger,
                bg: palette.accentDangerSoft,
                title: lf("polish_studio.banner.error_prefix", errorMessage),
                subtitle: nil,
                actionTitle: nil,
                action: nil
            )
        }
    }

    private func bannerCard(
        icon: String,
        tint: Color,
        bg: Color,
        title: String,
        subtitle: String?,
        actionTitle: String?,
        action: (() -> Void)?
    ) -> some View {
        HStack(spacing: PlumeMetrics.space2 + 2) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(tint)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                if let subtitle {
                    Text(subtitle)
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                }
            }
            Spacer(minLength: PlumeMetrics.space2)
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    .focusEffectDisabled()
            }
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, PlumeMetrics.space2)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(bg))
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .strokeBorder(tint.opacity(0.28), lineWidth: 1)
        )
    }

    private var emptyDraftCard: some View {
        PlumeGlassCard(elevation: .flat) {
            VStack(spacing: PlumeMetrics.space2) {
                Image(systemName: "text.bubble")
                    .font(.system(size: 24))
                    .foregroundStyle(palette.accentAi)
                Text(l("polish_studio.empty.title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                Text(l("polish_studio.empty.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .multilineTextAlignment(.center)
                if let onLoadDemoSample {
                    Button(l("polish_studio.empty.load_demo")) {
                        onLoadDemoSample()
                        onGenerate()
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                    .padding(.top, 4)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, PlumeMetrics.space4)
        }
    }

    private var loadingCard: some View {
        PlumeGlassCard(elevation: .flat, accentBarColor: palette.accentAi) {
            HStack(spacing: PlumeMetrics.space3) {
                ProgressView()
                    .controlSize(.small)
                Text(l("polish_studio.sheet.loading"))
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkSecondary)
                Spacer()
            }
            .padding(.vertical, PlumeMetrics.space2)
        }
    }

    // MARK: - 3-Style Side-by-Side Comparison + Selected Detail Inspector

    private func sideBySideVariantCards(_ variants: [ComposePolishVariant]) -> some View {
        HStack(alignment: .top, spacing: PlumeMetrics.space2) {
            ForEach(variants) { variant in
                let isSelected = (activeVariant?.id == variant.id)
                let factTint = variant.factReport.isClean ? palette.accentSuccess : palette.accentWarning

                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        selectedVariantKind = variant.kind
                    }
                } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 6) {
                            Image(systemName: variant.kind.sfSymbol)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(isSelected ? palette.accentAi : palette.inkSecondary)
                            Text(variant.title)
                                .plumeFont(PlumeTypography.rowSubjectUnread)
                                .fontWeight(.semibold)
                                .foregroundStyle(palette.inkPrimary)
                                .lineLimit(1)
                            Spacer(minLength: 0)
                            if isSelected {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.system(size: 12))
                                    .foregroundStyle(palette.accentAi)
                            }
                        }

                        Text(variant.rationale)
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkSecondary)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)

                        HStack(spacing: 6) {
                            HStack(spacing: 3) {
                                Image(systemName: variant.factReport.isClean ? "checkmark.shield" : "exclamationmark.triangle")
                                    .font(.system(size: 9.5, weight: .semibold))
                                Text(
                                    variant.factReport.isClean
                                        ? (variant.factReport.totalCount > 0
                                            ? "\(variant.factReport.preservedCount)/\(variant.factReport.totalCount)"
                                            : l("polish_studio.diff.mode.clean"))
                                        : "\(variant.factReport.missingTokens.count)"
                                )
                            }
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.semibold)
                            .foregroundStyle(factTint)

                            Spacer(minLength: 0)

                            let deltaText = variant.wordDeltaPercent == 0
                                ? l("polish_studio.diff.delta.even")
                                : "\(variant.wordDeltaPercent > 0 ? "+" : "")\(variant.wordDeltaPercent)%"
                            Text(deltaText)
                                .plumeFont(PlumeTypography.timestamp)
                                .foregroundStyle(variant.wordDeltaPercent < 0 ? palette.accentPrimary : palette.inkTertiary)
                        }
                    }
                    .padding(PlumeMetrics.space2 + 2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                            .fill(isSelected ? palette.accentAiSoft.opacity(palette.isDark ? 0.55 : 0.72) : palette.surfaceCard)
                    )
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                            .strokeBorder(
                                isSelected ? palette.accentAi.opacity(0.65) : palette.borderSubtle,
                                lineWidth: isSelected ? 1.5 : 1
                            )
                    )
                }
                .buttonStyle(PlumePressButtonStyle())
                .focusEffectDisabled()
            }
        }
    }

    private func selectedVariantDetailCard(_ variant: ComposePolishVariant) -> some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: PlumeMetrics.space3, leading: PlumeMetrics.space3, bottom: PlumeMetrics.space3, trailing: PlumeMetrics.space3),
            elevation: .card,
            accentBarColor: palette.accentAi
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                HStack(spacing: PlumeMetrics.space2) {
                    Image(systemName: variant.kind.sfSymbol)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(palette.accentAi)
                    Text(variant.title)
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                    Text("·")
                        .foregroundStyle(palette.inkTertiary)
                    Text(variant.kind.localizedSubtitle(localeCode: localeCode))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)
                    Spacer()
                }

                if !variant.subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(l("polish_studio.card.subject_label"))
                            .plumeFont(PlumeTypography.sectionHeader)
                            .foregroundStyle(palette.inkTertiary)
                        Text(variant.subject)
                            .plumeFont(PlumeTypography.rowSubjectUnread)
                            .foregroundStyle(palette.inkPrimary)
                            .textSelection(.enabled)
                    }
                    .padding(.horizontal, PlumeMetrics.space2 + 2)
                    .padding(.vertical, PlumeMetrics.space2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(palette.surfaceSubtle)
                    )
                }

                ComposePolishAiDiffStripView(
                    originalText: effectiveOriginalBody,
                    polishedText: variant.body,
                    originalSubject: effectiveOriginalSubject,
                    polishedSubject: variant.subject,
                    precomputedFactReport: variant.factReport,
                    precomputedWordDelta: variant.wordDeltaPercent,
                    isStreaming: false,
                    maxBodyHeight: 210,
                    initialMode: detailDiffMode,
                    mode: $detailDiffMode,
                    localeCode: localeCode
                )

                if let backGloss = variant.nativeBackGloss,
                   !backGloss.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Image(systemName: "arrow.triangle.2.circlepath")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(palette.accentPrimary)
                            Text(l("polish_studio.card.back_gloss_title"))
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(.semibold)
                                .foregroundStyle(palette.inkPrimary)
                            Text("· \(l("polish_studio.card.back_gloss_subtitle"))")
                                .plumeFont(PlumeTypography.timestamp)
                                .foregroundStyle(palette.inkTertiary)
                                .lineLimit(1)
                        }
                        Text(backGloss)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                            .textSelection(.enabled)
                    }
                    .padding(.horizontal, PlumeMetrics.space2 + 2)
                    .padding(.vertical, PlumeMetrics.space2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(palette.accentPrimarySoft.opacity(palette.isDark ? 0.55 : 0.72))
                    )
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .strokeBorder(palette.accentPrimary.opacity(0.24), lineWidth: 1)
                    )
                }

                HStack(spacing: PlumeMetrics.space2) {
                    Text(l("polish_studio.card.rationale_label") + ":")
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkSecondary)
                    Text(variant.rationale)
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(2)
                }
            }
        }
    }

    // MARK: - Footer Actions

    @ViewBuilder
    private var footerContent: some View {
        if hasSignature {
            HStack(spacing: 5) {
                Image(systemName: "signature")
                    .font(.system(size: 10.5))
                    .foregroundStyle(palette.inkTertiary)
                Text(l("polish_studio.footer.signature_note"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                    .lineLimit(1)
            }
        }

        Spacer(minLength: PlumeMetrics.space2)

        if let variant = activeVariant {
            let isCopied = copiedVariantId == variant.id

            Button {
                onCopyVariant(variant)
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: isCopied ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 10.5, weight: .semibold))
                    Text(isCopied ? l("polish_studio.action.copied") : l("polish_studio.action.copy"))
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .focusEffectDisabled()

            Button(l("polish_studio.action.apply_subject")) {
                onApplyVariant(variant, .subjectOnly)
                dismiss()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(variant.subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .focusEffectDisabled()

            Button(l("polish_studio.action.apply_body")) {
                onApplyVariant(variant, .bodyOnly)
                dismiss()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .focusEffectDisabled()

            Button(l("polish_studio.action.apply_both")) {
                onApplyVariant(variant, .subjectAndBody)
                dismiss()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .focusEffectDisabled()
        }
    }
}
