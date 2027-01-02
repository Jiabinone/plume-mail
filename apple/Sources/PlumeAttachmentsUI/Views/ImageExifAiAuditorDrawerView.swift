import PlumeAppCore
import PlumeAttachmentsKit
import PlumeModels
import SwiftUI

/// Collapsible 320pt trailing Atelier drawer inside `ImageMetadataInspectorSheetView` hosting
/// zero-pixel AI EXIF Privacy Risk Auditing (verdict, score, 1-click Apply/Undo scrub preset,
/// leak vector cards) and side-by-side Bilingual IPTC/XMP/EXIF Tag Translation.
package struct ImageExifAiAuditorDrawerView: View {
    @Bindable package var store: AppStore
    package let report: ImageMetadataInspectionReport
    package let scrubOptions: ImageMetadataScrubOptions
    package let scrubResult: ImageMetadataScrubResult?
    @Binding package var activeTab: ImageExifAiDrawerTab
    @Binding package var targetLanguage: TranslationTargetLanguage
    package let auditReport: ImageExifAiAuditReport?
    package let bilingualTags: ImageExifBilingualTagResult?
    package let isRunningAudit: Bool
    package let isRunningTags: Bool
    package let errorMessage: String?
    package let canUndoPreset: Bool
    package let onRefresh: () -> Void
    package let onRunAudit: () -> Void
    package let onRunTags: () -> Void
    package let onApplyPreset: (ImageExifRecommendedPreset) -> Void
    package let onUndoPreset: () -> Void
    package let onCopyTagItem: (ImageExifBilingualTagItem) -> Void
    package let onCopyMarkdown: () -> Void
    package let onOpenClearanceStudio: () -> Void
    package let onClose: () -> Void
    package let onOpenAiSettings: () -> Void

    @Environment(\.plumePalette) private var palette

    private var localeCode: String { store.effectiveLocaleCode }
    private var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode || report.isDemoSample }
    private var isAiLive: Bool { store.settings.ai.enabled }
    private var isBusy: Bool { activeTab == .audit ? isRunningAudit : isRunningTags }

    package var body: some View {
        VStack(spacing: 0) {
            topHeaderBar
            Divider().overlay(palette.borderSubtle)
            modeSwitcherBar
            Divider().overlay(palette.borderSubtle)

            if !isDemoActive && !isAiLive {
                aiDisabledBanner
                Divider().overlay(palette.borderSubtle)
            }

            Group {
                switch activeTab {
                case .audit:
                    auditTabContent
                case .bilingualTags:
                    bilingualTagsTabContent
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            Divider().overlay(palette.borderSubtle)
            drawerFooterBar
        }
        .background(palette.canvasList)
    }

    // MARK: - Header & Mode Switcher

    private var topHeaderBar: some View {
        HStack(spacing: 6) {
            Image(systemName: "sparkles")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(palette.accentAi)
            Text(l("image_exif_ai.drawer.title"))
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)

            Spacer(minLength: 4)

            Picker("", selection: $targetLanguage) {
                ForEach(TranslationTargetLanguage.allCases) { lang in
                    Text(lang.nativeName).tag(lang)
                }
            }
            .labelsHidden()
            .controlSize(.small)
            .frame(width: 88)
            .help(l("image_exif_ai.drawer.language_label"))

            PlumeIconButton(
                systemImage: "arrow.clockwise",
                size: 22,
                iconSize: 10,
                helpText: l("image_exif_ai.drawer.refresh_help"),
                accessibilityLabelText: l("image_exif_ai.drawer.refresh_help"),
                action: onRefresh
            )
            .disabled(isBusy)

            PlumeIconButton(
                systemImage: "xmark",
                size: 22,
                iconSize: 10,
                helpText: l("image_exif_ai.drawer.close_help"),
                accessibilityLabelText: l("image_exif_ai.drawer.close_help"),
                action: onClose
            )
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, 8)
        .background(palette.surfaceCard)
    }

    private var modeSwitcherBar: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                HStack(spacing: 2) {
                    ForEach(ImageExifAiDrawerTab.allCases) { tab in
                        let isSelected = activeTab == tab
                        Button { activeTab = tab } label: {
                            HStack(spacing: 4) {
                                Image(systemName: tab.sfSymbolName)
                                    .font(.system(size: 10, weight: .semibold))
                                Text(l(tab.l10nKey))
                                    .plumeFont(PlumeTypography.timestamp)
                                    .fontWeight(isSelected ? .semibold : .medium)
                                    .lineLimit(1)
                            }
                            .foregroundStyle(isSelected ? palette.inkPrimary : palette.inkSecondary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4.5)
                            .background(
                                PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1)
                                    .fill(isSelected ? palette.surfaceCardElevated : Color.clear)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(2)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))

                Spacer(minLength: 4)
                activeStatusPill
            }

            HStack(spacing: 5) {
                Image(systemName: "eye.slash.fill")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(palette.accentSuccess)
                Text(l("image_exif_ai.drawer.zero_pixel_badge"))
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, 7)
    }

    @ViewBuilder
    private var activeStatusPill: some View {
        if activeTab == .audit, let audit = auditReport {
            if audit.fromCache {
                statusPill(l("image_exif_ai.badge.cached"), fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
            } else if audit.isDemo || isDemoActive {
                statusPill(l("image_exif_ai.badge.demo"), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
            } else if audit.usedFallback {
                statusPill(l("image_exif_ai.badge.local"), fg: palette.accentWarning, bg: palette.accentWarningSoft)
            } else {
                statusPill(l("image_exif_ai.badge.live"), fg: palette.accentAi, bg: palette.accentAiSoft)
            }
        } else if activeTab == .bilingualTags, let tags = bilingualTags {
            if tags.fromCache {
                statusPill(l("image_exif_ai.badge.cached"), fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
            } else if tags.isDemo || isDemoActive {
                statusPill(l("image_exif_ai.badge.demo"), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
            } else if tags.usedFallback {
                statusPill(l("image_exif_ai.badge.local"), fg: palette.accentWarning, bg: palette.accentWarningSoft)
            } else {
                statusPill(l("image_exif_ai.badge.live"), fg: palette.accentAi, bg: palette.accentAiSoft)
            }
        }
    }

    private var aiDisabledBanner: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .top, spacing: 6) {
                Image(systemName: "cpu")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(palette.accentWarning)
                    .padding(.top, 1)
                Text(l("image_exif_ai.ai_disabled.banner"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Button(l("image_exif_ai.ai_disabled.open_settings"), action: onOpenAiSettings)
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .foregroundStyle(palette.accentPrimary)
                .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, 7)
        .background(palette.accentWarningSoft)
    }

    // MARK: - Audit Tab

    @ViewBuilder
    private var auditTabContent: some View {
        if isRunningAudit {
            loadingPane(l("image_exif_ai.audit.loading"))
        } else if let errorMessage {
            errorPane(errorMessage, retryAction: onRunAudit)
        } else if let audit = auditReport {
            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    scoreAndVerdictCard(audit)
                    executiveSummaryCard(audit)
                    recommendedPresetCard(audit.recommendedPreset)
                    findingsSection(audit.findings)
                }
                .padding(PlumeMetrics.space3)
            }
        } else {
            emptyActionPane(
                icon: "shield.lefthalf.filled",
                message: l("image_exif_ai.audit.empty"),
                buttonTitle: l("image_exif_ai.audit.run_now"),
                action: onRunAudit
            )
        }
    }

    private func scoreAndVerdictCard(_ audit: ImageExifAiAuditReport) -> some View {
        let (fg, bg) = verdictColors(audit.verdict)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                HStack(spacing: 4) {
                    Image(systemName: audit.verdict.sfSymbolName)
                        .font(.system(size: 10.5, weight: .semibold))
                    Text(l(audit.verdict.l10nKey))
                        .font(.system(size: 10.5, weight: .semibold))
                        .lineLimit(1)
                }
                .foregroundStyle(fg)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Capsule().fill(bg))

                Spacer(minLength: 4)

                Text(lf("image_exif_ai.audit.score_value", Int64(audit.riskScore)))
                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                    .foregroundStyle(fg)
                    .monospacedDigit()
            }

            VStack(alignment: .leading, spacing: 3) {
                GeometryReader { proxy in
                    let fraction = CGFloat(max(0, min(100, audit.riskScore))) / 100.0
                    ZStack(alignment: .leading) {
                        Capsule().fill(palette.surfaceSubtle)
                        Capsule()
                            .fill(fg)
                            .frame(width: max(6, proxy.size.width * fraction))
                    }
                }
                .frame(height: 5)

                Text(l("image_exif_ai.audit.score_label"))
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(palette.inkTertiary)
            }
        }
        .padding(PlumeMetrics.space3)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func executiveSummaryCard(_ audit: ImageExifAiAuditReport) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(l("image_exif_ai.audit.summary_heading"))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkTertiary)
                .textCase(.uppercase)
            Text(audit.executiveSummary)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(PlumeMetrics.space3)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func recommendedPresetCard(_ preset: ImageExifRecommendedPreset) -> some View {
        let alreadyMatches = preset.matches(scrubOptions)
        return VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Image(systemName: "wand.and.stars")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
                Text(l("image_exif_ai.audit.preset_heading"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkTertiary)
                    .textCase(.uppercase)
                Spacer()
            }

            Text(preset.rationale)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 6) {
                Button { onApplyPreset(preset) } label: {
                    HStack(spacing: 4) {
                        Image(systemName: alreadyMatches ? "checkmark.circle.fill" : "slider.horizontal.3")
                            .font(.system(size: 10.5, weight: .semibold))
                        Text(l(alreadyMatches ? "image_exif_ai.audit.preset_applied" : "image_exif_ai.audit.apply_preset"))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.semibold)
                    }
                    .foregroundStyle(alreadyMatches ? palette.accentSuccess : palette.inkOnAccent)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(alreadyMatches ? palette.accentSuccessSoft : palette.accentAi)
                    )
                }
                .buttonStyle(PlumePressButtonStyle())
                .focusEffectDisabled()
                .disabled(alreadyMatches)

                if canUndoPreset {
                    Button(action: onUndoPreset) {
                        Text(l("image_exif_ai.audit.undo_preset"))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.medium)
                            .foregroundStyle(palette.inkSecondary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                    }
                    .buttonStyle(PlumePressButtonStyle())
                    .focusEffectDisabled()
                }
                Spacer()
            }
        }
        .padding(PlumeMetrics.space3)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.accentAiSoft.opacity(palette.isDark ? 0.35 : 0.55)))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.accentAi.opacity(0.24), lineWidth: 1))
    }

    private func findingsSection(_ findings: [ImageExifLeakFinding]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(lf("image_exif_ai.audit.findings_heading", Int64(findings.count)))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkTertiary)
                .textCase(.uppercase)

            if findings.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.seal.fill").foregroundStyle(palette.accentSuccess)
                    Text(l("image_exif_ai.audit.findings_empty"))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                }
                .padding(PlumeMetrics.space3)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
            } else {
                ForEach(findings) { finding in
                    findingCard(finding)
                }
            }
        }
    }

    private func findingCard(_ finding: ImageExifLeakFinding) -> some View {
        let (fg, bg) = severityColors(finding.severity)
        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 5) {
                Image(systemName: finding.kind.sfSymbolName)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(fg)
                Text(l(finding.kind.l10nKey))
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
                Spacer(minLength: 4)
                Text(l(finding.severity.l10nKey))
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(fg)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1.5)
                    .background(Capsule().fill(bg))
            }

            Text(finding.title)
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)

            Text(finding.explanation)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)

            if !finding.evidenceKeys.isEmpty {
                AttachmentFlowLayout(horizontalSpacing: 4, verticalSpacing: 4) {
                    ForEach(finding.evidenceKeys, id: \.self) { key in
                        Text(key)
                            .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                            .foregroundStyle(palette.inkSecondary)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.surfaceSubtle))
                    }
                }
            }

            if !finding.remediationHint.isEmpty {
                Text(finding.remediationHint)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(fg)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(bg.opacity(0.65)))
            }
        }
        .padding(9)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Bilingual Tags Tab

    @ViewBuilder
    private var bilingualTagsTabContent: some View {
        if isRunningTags {
            loadingPane(l("image_exif_ai.bilingual.loading"))
        } else if let errorMessage {
            errorPane(errorMessage, retryAction: onRunTags)
        } else if let tags = bilingualTags {
            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    HStack(spacing: 6) {
                        Text(tags.summaryNote)
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer()
                        if tags.glossaryTermCount > 0 {
                            statusPill(
                                lf("image_exif_ai.bilingual.glossary_badge", Int64(tags.glossaryTermCount)),
                                fg: palette.accentPrimary,
                                bg: palette.accentPrimarySoft
                            )
                        }
                    }

                    if tags.items.isEmpty {
                        Text(l("image_exif_ai.bilingual.none_found"))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                            .padding(PlumeMetrics.space3)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                    } else {
                        ForEach(tags.items) { tagItem in
                            bilingualTagCard(tagItem, targetLang: tags.targetLanguage)
                        }
                    }
                }
                .padding(PlumeMetrics.space3)
            }
        } else {
            emptyActionPane(
                icon: "character.book.closed",
                message: l("image_exif_ai.bilingual.empty"),
                buttonTitle: l("image_exif_ai.bilingual.run_now"),
                action: onRunTags
            )
        }
    }

    private func bilingualTagCard(_ item: ImageExifBilingualTagItem, targetLang: TranslationTargetLanguage) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Circle()
                    .fill(item.isSensitive ? palette.accentWarning : palette.inkTertiary)
                    .frame(width: 6.5, height: 6.5)
                Text(item.rawKey)
                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                if item.isSensitive {
                    statusPill(
                        l("image_exif_ai.bilingual.sensitive_tag"),
                        fg: palette.accentWarning,
                        bg: palette.accentWarningSoft
                    )
                }
                Spacer(minLength: 4)
                PlumeIconButton(
                    systemImage: "doc.on.doc",
                    size: 20,
                    iconSize: 9.5,
                    helpText: l("image_exif_ai.bilingual.copy_item"),
                    accessibilityLabelText: l("image_exif_ai.bilingual.copy_item")
                ) {
                    onCopyTagItem(item)
                }
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(l("image_exif_ai.bilingual.original_label"))
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(palette.inkTertiary)
                Text(item.originalValue)
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }

            Divider().overlay(palette.borderSubtle)

            VStack(alignment: .leading, spacing: 2) {
                Text(lf("image_exif_ai.bilingual.translated_label", targetLang.nativeName))
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
                Text(item.translatedValue)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
        }
        .padding(9)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Footer & Helpers

    private var drawerFooterBar: some View {
        HStack(spacing: 6) {
            Button(action: onCopyMarkdown) {
                HStack(spacing: 4) {
                    Image(systemName: "doc.on.doc").font(.system(size: 10.5, weight: .semibold))
                    Text(l("image_exif_ai.footer.copy_markdown"))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.medium)
                        .lineLimit(1)
                }
                .foregroundStyle(palette.inkPrimary)
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
            .disabled(auditReport == nil && bilingualTags == nil)

            Spacer(minLength: 4)

            Button(action: onOpenClearanceStudio) {
                HStack(spacing: 4) {
                    Image(systemName: "envelope.badge.shield.half.filled").font(.system(size: 10.5, weight: .semibold))
                    Text(l("image_exif_ai.footer.clearance_studio"))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .lineLimit(1)
                }
                .foregroundStyle(palette.inkOnAccent)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAi))
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, 8)
        .background(palette.surfaceCard)
    }

    private func loadingPane(_ message: String) -> some View {
        VStack(spacing: PlumeMetrics.space3) {
            Spacer()
            ProgressView().controlSize(.regular)
            Text(message).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                .multilineTextAlignment(.center)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(PlumeMetrics.space4)
    }

    private func errorPane(_ message: String, retryAction: @escaping () -> Void) -> some View {
        VStack(spacing: PlumeMetrics.space3) {
            Spacer()
            Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 22)).foregroundStyle(palette.accentDanger)
            Text(message).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                .multilineTextAlignment(.center)
            Button(l("image_exif_ai.audit.retry"), action: retryAction)
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(PlumeMetrics.space4)
    }

    private func emptyActionPane(icon: String, message: String, buttonTitle: String, action: @escaping () -> Void) -> some View {
        VStack(spacing: PlumeMetrics.space3) {
            Spacer()
            Image(systemName: icon).font(.system(size: 24)).foregroundStyle(palette.accentAi)
            Text(message).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                .multilineTextAlignment(.center)
            Button(buttonTitle, action: action)
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(PlumeMetrics.space4)
    }

    private func statusPill(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .font(.system(size: 9.5, weight: .semibold))
            .foregroundStyle(fg)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Capsule().fill(bg))
            .lineLimit(1)
    }

    private func verdictColors(_ verdict: ImageExifPrivacyVerdict) -> (Color, Color) {
        switch verdict {
        case .clearToShare: (palette.accentSuccess, palette.accentSuccessSoft)
        case .scrubBeforeExternalShare: (palette.accentWarning, palette.accentWarningSoft)
        case .highRiskHold: (palette.accentDanger, palette.accentDangerSoft)
        }
    }

    private func severityColors(_ severity: ImageExifRiskSeverity) -> (Color, Color) {
        switch severity {
        case .low: (palette.accentPrimary, palette.accentPrimarySoft)
        case .medium: (palette.accentWarning, palette.accentWarningSoft)
        case .high: (palette.accentDanger, palette.accentDangerSoft)
        }
    }

    private func l(_ key: String) -> String { ImageExifAiAuditorL10n.string(key, localeCode: localeCode) }
    private func lf(_ key: String, _ args: CVarArg...) -> String {
        String(format: ImageExifAiAuditorL10n.string(key, localeCode: localeCode), locale: Locale(identifier: localeCode), arguments: args)
    }
}
