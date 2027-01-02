import PlumeAppCore
import PlumeAttachmentsKit
import PlumeModels
import SwiftUI

/// Collapsible 310pt trailing Atelier drawer inside `ZipArchiveInspectorSheetView` hosting
/// the AI Deliverable Audit (extraction guidance, package archetype, category rollup, clickable
/// forensic risk insights, completeness checklist) and Bilingual Filename Tree.
package struct ZipArchiveAiManifestDrawerView: View {
    @Bindable package var store: AppStore
    package let report: ZipArchiveInspectionReport
    @Binding package var activeTab: ZipAiDrawerTab
    @Binding package var showInlineBilingualPaths: Bool
    @Binding package var targetLanguage: TranslationTargetLanguage
    package let brief: ZipAiManifestBrief?
    package let translation: ZipAiFilenameTranslation?
    package let isRunningBrief: Bool
    package let isRunningTranslation: Bool
    package let errorMessage: String?
    package let selectedEntryId: Int?
    @Binding package var selectedFollowUpEntryIds: Set<Int>
    @Binding package var selectedFollowUpCheckIds: Set<String>
    package let onRefresh: () -> Void
    package let onRunBrief: () -> Void
    package let onRunTranslation: () -> Void
    package let onSelectEntry: (Int) -> Void
    package let onCopyBilingualManifest: () -> Void
    package let onOpenReplyStudio: () -> Void
    package let onClose: () -> Void
    package let onOpenAiSettings: () -> Void

    @Environment(\.plumePalette) private var palette

    private var localeCode: String { store.effectiveLocaleCode }
    private var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode }
    private var isAiLive: Bool { store.settings.ai.enabled }
    private var isBusy: Bool { activeTab == .audit ? isRunningBrief : isRunningTranslation }
    private var totalSelectedForReply: Int { selectedFollowUpEntryIds.count + selectedFollowUpCheckIds.count }

    package var body: some View {
        VStack(spacing: 0) {
            topHeaderBar
            Divider().overlay(palette.borderSubtle)
            tabSwitcherBar
            Divider().overlay(palette.borderSubtle)

            if !isDemoActive && !isAiLive {
                aiDisabledBanner
                Divider().overlay(palette.borderSubtle)
            }

            Group {
                switch activeTab {
                case .audit:
                    auditTabContent
                case .bilingual:
                    bilingualTabContent
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            Divider().overlay(palette.borderSubtle)
            drawerFooterBar
        }
        .background(palette.canvasList)
    }

    // MARK: - Top Header & Tab Bar

    private var topHeaderBar: some View {
        HStack(spacing: 6) {
            Image(systemName: "sparkles")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(palette.accentAi)
            Text(l("zip_ai.drawer.title"))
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
            .help(l("zip_ai.drawer.language_label"))

            PlumeIconButton(
                systemImage: "arrow.clockwise",
                size: 22,
                iconSize: 10,
                helpText: l("zip_ai.drawer.refresh_help"),
                accessibilityLabelText: l("zip_ai.drawer.refresh_help"),
                action: onRefresh
            )
            .disabled(isBusy)

            PlumeIconButton(
                systemImage: "xmark",
                size: 22,
                iconSize: 10,
                helpText: l("zip_ai.drawer.close_help"),
                accessibilityLabelText: l("zip_ai.drawer.close_help"),
                action: onClose
            )
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, 8)
        .background(palette.surfaceCard)
    }

    private var tabSwitcherBar: some View {
        HStack(spacing: 6) {
            HStack(spacing: 2) {
                ForEach(ZipAiDrawerTab.allCases) { tab in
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
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, 7)
    }

    @ViewBuilder
    private var activeStatusPill: some View {
        if activeTab == .audit, let brief {
            if brief.fromCache {
                statusPill(l("zip_ai.badge.cached"), fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
            } else if isDemoActive {
                statusPill(l("zip_ai.badge.demo"), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
            } else if brief.isHeuristicFallback {
                statusPill(l("zip_ai.badge.local"), fg: palette.accentWarning, bg: palette.accentWarningSoft)
            } else {
                statusPill(l("zip_ai.badge.live"), fg: palette.accentAi, bg: palette.accentAiSoft)
            }
        } else if activeTab == .bilingual, let translation {
            if translation.fromCache {
                statusPill(l("zip_ai.badge.cached"), fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
            } else if isDemoActive {
                statusPill(l("zip_ai.badge.demo"), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
            } else {
                statusPill(l("zip_ai.badge.live"), fg: palette.accentAi, bg: palette.accentAiSoft)
            }
        }
    }

    private var aiDisabledBanner: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .top, spacing: 6) {
                Image(systemName: "cpu")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(palette.accentWarning)
                    .padding(.top, 1)
                Text(l("zip_ai.ai_disabled.banner"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Button(l("zip_ai.ai_disabled.open_settings"), action: onOpenAiSettings)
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
        if isRunningBrief {
            loadingPane(l("zip_ai.audit.loading"))
        } else if let errorMessage {
            errorPane(errorMessage, retryAction: onRunBrief)
        } else if let brief {
            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    guidanceVerdictCard(brief)
                    if !brief.categories.isEmpty {
                        categoriesSection(brief.categories)
                    }
                    riskInsightsSection(brief.riskInsights)
                    if !brief.deliverableChecks.isEmpty {
                        deliverableChecksSection(brief.deliverableChecks)
                    }
                }
                .padding(PlumeMetrics.space3)
            }
        } else {
            emptyActionPane(
                icon: "checklist.checked",
                message: l("zip_ai.audit.empty"),
                buttonTitle: l("zip_ai.audit.run_now"),
                action: onRunBrief
            )
        }
    }

    private func guidanceVerdictCard(_ brief: ZipAiManifestBrief) -> some View {
        let (fg, bg) = guidanceColors(brief.extractionGuidance)
        let srcLang = TranslationTargetLanguage.from(code: brief.detectedSourceLanguage)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                HStack(spacing: 4) {
                    Image(systemName: brief.extractionGuidance.sfSymbolName)
                        .font(.system(size: 10, weight: .semibold))
                    Text(l(brief.extractionGuidance.l10nKey))
                        .font(.system(size: 10.5, weight: .semibold))
                }
                .foregroundStyle(fg)
                .padding(.horizontal, 7)
                .padding(.vertical, 2.5)
                .background(Capsule().fill(bg))
                .fixedSize(horizontal: true, vertical: false)

                Spacer(minLength: 4)

                Text(lf("zip_ai.badge.source_lang", srcLang.nativeName))
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(palette.inkTertiary)
                    .lineLimit(1)
            }

            statusPill(brief.packageType, fg: palette.accentAi, bg: palette.accentAiSoft)

            Text(brief.headline)
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)

            Text(brief.summary)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)

            Divider().overlay(palette.borderSubtle)

            Text(l("zip_ai.audit.guidance_heading"))
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(palette.inkTertiary)
                .textCase(.uppercase)

            Text(brief.guidanceRationale)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.surfaceCard))
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                .strokeBorder(fg.opacity(0.32), lineWidth: 1)
        )
    }

    private func categoriesSection(_ categories: [ZipAiCategoryRollup]) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(l("zip_ai.audit.categories_heading"))
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(palette.inkTertiary)
                .textCase(.uppercase)

            AttachmentFlowLayout(horizontalSpacing: 5, verticalSpacing: 5) {
                ForEach(categories) { cat in
                    HStack(spacing: 4) {
                        Text(cat.categoryName)
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(palette.inkPrimary)
                        Text("\(cat.fileCount)")
                            .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(palette.accentPrimary)
                            .padding(.horizontal, 4.5)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(palette.accentPrimarySoft))
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                    .help(cat.summary)
                }
            }
        }
    }

    private func riskInsightsSection(_ insights: [ZipAiFindingInsight]) -> some View {
        let selectedRiskCount = insights.compactMap(\.entryId).filter { selectedFollowUpEntryIds.contains($0) }.count
        return VStack(alignment: .leading, spacing: 6) {
            VStack(alignment: .leading, spacing: 2) {
                Text(lf("zip_ai.audit.risks_heading", Int64(selectedRiskCount), Int64(insights.count)))
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(palette.inkTertiary)
                    .textCase(.uppercase)
                Text(l("zip_ai.audit.risks_hint"))
                    .font(.system(size: 9.5))
                    .foregroundStyle(palette.inkTertiary)
            }

            if insights.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.shield.fill")
                        .font(.system(size: 11.5))
                        .foregroundStyle(palette.accentSuccess)
                    Text(l("zip_ai.audit.no_risks"))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                }
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentSuccessSoft.opacity(0.55)))
            } else {
                ForEach(insights) { insight in
                    riskInsightCard(insight)
                }
            }
        }
    }

    private func riskInsightCard(_ insight: ZipAiFindingInsight) -> some View {
        let (fg, bg) = severityColors(insight.severity)
        let isFocused = insight.entryId != nil && selectedEntryId == insight.entryId
        let isChecked = insight.entryId.map { selectedFollowUpEntryIds.contains($0) } ?? false
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)

        return HStack(alignment: .top, spacing: 6) {
            if let entryId = insight.entryId {
                Button {
                    if isChecked { selectedFollowUpEntryIds.remove(entryId) }
                    else { selectedFollowUpEntryIds.insert(entryId) }
                } label: {
                    Image(systemName: isChecked ? "checkmark.square.fill" : "square")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(isChecked ? palette.accentAi : palette.inkTertiary)
                        .padding(.top, 2)
                }
                .buttonStyle(.plain)
            }

            Button {
                if let entryId = insight.entryId { onSelectEntry(entryId) }
            } label: {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 5) {
                        Circle().fill(fg).frame(width: 6, height: 6)
                        Text(insight.entryPath)
                            .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(palette.inkPrimary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Spacer(minLength: 2)
                        if insight.entryId != nil {
                            Text(l("zip_ai.audit.locate_entry"))
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(fg)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1.5)
                                .background(Capsule().fill(bg))
                        }
                    }

                    Text(insight.plainExplanation)
                        .font(.system(size: 10.5))
                        .foregroundStyle(palette.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)

                    if !insight.recommendedAction.isEmpty {
                        Text(insight.recommendedAction)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(fg)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.plain)
        }
        .padding(8)
        .background(shape.fill(isFocused ? palette.surfaceSelection : palette.surfaceCard))
        .overlay(shape.strokeBorder(isFocused ? palette.surfaceSelectionBorder : fg.opacity(0.28), lineWidth: isFocused ? 1.25 : 1))
    }

    private func deliverableChecksSection(_ checks: [ZipAiDeliverableCheck]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            VStack(alignment: .leading, spacing: 2) {
                Text(lf("zip_ai.audit.checks_heading", Int64(checks.count)))
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(palette.inkTertiary)
                    .textCase(.uppercase)
                Text(l("zip_ai.audit.checks_hint"))
                    .font(.system(size: 9.5))
                    .foregroundStyle(palette.inkTertiary)
            }

            ForEach(checks) { check in
                let isChecked = selectedFollowUpCheckIds.contains(check.id)
                let (fg, bg) = checkStatusColors(check.status)
                let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)

                HStack(alignment: .top, spacing: 6) {
                    Button {
                        if isChecked { selectedFollowUpCheckIds.remove(check.id) }
                        else { selectedFollowUpCheckIds.insert(check.id) }
                    } label: {
                        Image(systemName: isChecked ? "checkmark.square.fill" : "square")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(isChecked ? palette.accentAi : palette.inkTertiary)
                            .padding(.top, 2)
                    }
                    .buttonStyle(.plain)

                    Button {
                        if let entryId = check.matchedEntryId { onSelectEntry(entryId) }
                    } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 5) {
                                Image(systemName: check.status.sfSymbolName)
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundStyle(fg)
                                Text(check.label)
                                    .plumeFont(PlumeTypography.timestamp)
                                    .fontWeight(.semibold)
                                    .foregroundStyle(palette.inkPrimary)
                                    .lineLimit(1)
                                Spacer(minLength: 2)
                                statusPill(l(check.status.l10nKey), fg: fg, bg: bg)
                            }
                            if !check.note.isEmpty {
                                Text(check.note)
                                    .font(.system(size: 10))
                                    .foregroundStyle(palette.inkSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(.plain)
                }
                .padding(8)
                .background(shape.fill(isChecked ? palette.accentAiSoft.opacity(0.45) : palette.surfaceCard))
                .overlay(shape.strokeBorder(isChecked ? palette.accentAi.opacity(0.35) : palette.borderSubtle, lineWidth: 1))
            }
        }
    }

    // MARK: - Bilingual Path Tree Tab

    @ViewBuilder
    private var bilingualTabContent: some View {
        if isRunningTranslation {
            loadingPane(l("zip_ai.bilingual.loading"))
        } else if let errorMessage {
            errorPane(errorMessage, retryAction: onRunTranslation)
        } else if !isDemoActive && !isAiLive {
            emptyActionPane(
                icon: "globe",
                message: l("zip_ai.bilingual.ai_disabled_empty"),
                buttonTitle: l("zip_ai.ai_disabled.open_settings"),
                action: onOpenAiSettings
            )
        } else if let translation {
            VStack(spacing: 0) {
                bilingualToolbar(translation)
                Divider().overlay(palette.borderSubtle)

                ScrollView {
                    LazyVStack(spacing: 6) {
                        ForEach(report.entries.prefix(ZipArchiveAiEngine.maxTranslatableEntries)) { entry in
                            bilingualEntryCard(entry, translated: translation.translatedPathsByEntryId[entry.id])
                        }

                        if translation.wasTruncated {
                            HStack(alignment: .top, spacing: 5) {
                                Image(systemName: "info.circle")
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(palette.inkTertiary)
                                Text(l("zip_ai.bilingual.truncated_notice"))
                                    .font(.system(size: 10))
                                    .foregroundStyle(palette.inkTertiary)
                            }
                            .padding(.top, 4)
                        }
                    }
                    .padding(PlumeMetrics.space3)
                }
            }
        } else {
            emptyActionPane(
                icon: "globe",
                message: l("zip_ai.bilingual.empty"),
                buttonTitle: l("zip_ai.bilingual.run_now"),
                action: onRunTranslation
            )
        }
    }

    private func bilingualToolbar(_ translation: ZipAiFilenameTranslation) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(l("zip_ai.bilingual.inline_label"))
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(palette.inkTertiary)

                HStack(spacing: 2) {
                    inlineModePill(title: l("zip_ai.bilingual.mode.original"), selected: !showInlineBilingualPaths) {
                        showInlineBilingualPaths = false
                    }
                    inlineModePill(title: l("zip_ai.bilingual.mode.bilingual"), selected: showInlineBilingualPaths) {
                        showInlineBilingualPaths = true
                    }
                }
                .padding(2)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1).fill(palette.surfaceSubtle))

                Spacer(minLength: 2)
            }

            HStack(spacing: 6) {
                statusPill(
                    lf("zip_ai.bilingual.count_badge", Int64(translation.translatedPathsByEntryId.count)),
                    fg: palette.accentPrimary,
                    bg: palette.accentPrimarySoft
                )
                if translation.glossaryTermsApplied > 0 {
                    statusPill(
                        lf("zip_ai.bilingual.glossary_badge", Int64(translation.glossaryTermsApplied)),
                        fg: palette.accentAi,
                        bg: palette.accentAiSoft
                    )
                }
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, 7)
        .background(palette.surfaceCard)
    }

    private func inlineModePill(title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 10, weight: selected ? .semibold : .medium))
                .foregroundStyle(selected ? palette.accentPrimary : palette.inkSecondary)
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                        .fill(selected ? palette.accentPrimarySoft : Color.clear)
                )
        }
        .buttonStyle(.plain)
    }

    private func bilingualEntryCard(_ entry: ZipEntryInfo, translated: String?) -> some View {
        let isFocused = selectedEntryId == entry.id
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return Button { onSelectEntry(entry.id) } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 5) {
                    Image(systemName: entry.isDirectory ? "folder.fill" : "doc")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(entry.findings.isEmpty ? palette.inkTertiary : palette.accentWarning)
                    Text(entry.entryPath)
                        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer(minLength: 0)
                }

                HStack(spacing: 5) {
                    Image(systemName: "globe")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(palette.accentAi)
                    Text(translated ?? entry.entryPath)
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
            }
            .padding(8)
            .background(shape.fill(isFocused ? palette.surfaceSelection : palette.canvasDetail))
            .overlay(shape.strokeBorder(isFocused ? palette.surfaceSelectionBorder : palette.borderSubtle, lineWidth: isFocused ? 1.25 : 1))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Footer & Helpers

    private var drawerFooterBar: some View {
        VStack(spacing: 6) {
            Button(action: onOpenReplyStudio) {
                HStack(spacing: 5) {
                    Image(systemName: "envelope.badge.shield.half.filled")
                        .font(.system(size: 11, weight: .semibold))
                    Text(totalSelectedForReply > 0
                         ? lf("zip_ai.drawer.draft_reply_count", Int64(totalSelectedForReply))
                         : l("zip_ai.drawer.draft_reply"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .lineLimit(1)
                }
                .foregroundStyle(palette.inkOnAccent)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 7)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAi))
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()

            Button(action: onCopyBilingualManifest) {
                HStack(spacing: 5) {
                    Image(systemName: "doc.on.doc")
                        .font(.system(size: 10.5, weight: .semibold))
                    Text(l("zip_ai.drawer.copy_manifest"))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.medium)
                }
                .foregroundStyle(palette.inkPrimary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 5.5)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
            .disabled(brief == nil && translation == nil)
        }
        .padding(PlumeMetrics.space3)
        .background(palette.surfaceCard)
    }

    private func loadingPane(_ message: String) -> some View {
        VStack(spacing: 10) {
            Spacer()
            ProgressView().controlSize(.small)
            Text(message)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 16)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func errorPane(_ message: String, retryAction: @escaping () -> Void) -> some View {
        VStack(spacing: 10) {
            Spacer()
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 20))
                .foregroundStyle(palette.accentDanger)
            Text(message)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.accentDanger)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 16)
            Button(l("zip_ai.drawer.retry"), action: retryAction)
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func emptyActionPane(icon: String, message: String, buttonTitle: String, action: @escaping () -> Void) -> some View {
        VStack(spacing: 10) {
            Spacer()
            Image(systemName: icon)
                .font(.system(size: 22))
                .foregroundStyle(palette.inkTertiary)
            Text(message)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 16)
            Button(buttonTitle, action: action)
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func statusPill(_ title: String, fg: Color, bg: Color) -> some View {
        Text(title)
            .font(.system(size: 9.5, weight: .semibold))
            .foregroundStyle(fg)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule().fill(bg))
            .fixedSize(horizontal: true, vertical: false)
    }

    private func guidanceColors(_ guidance: ZipAiExtractionGuidance) -> (Color, Color) {
        switch guidance {
        case .safeAll: (palette.accentSuccess, palette.accentSuccessSoft)
        case .selectiveSafeOnly: (palette.accentWarning, palette.accentWarningSoft)
        case .quarantineReject: (palette.accentDanger, palette.accentDangerSoft)
        }
    }

    private func severityColors(_ severity: ZipRiskSeverity) -> (Color, Color) {
        switch severity {
        case .safe: (palette.accentSuccess, palette.accentSuccessSoft)
        case .caution: (palette.accentWarning, palette.accentWarningSoft)
        case .high: (palette.accentDanger, palette.accentDangerSoft)
        }
    }

    private func checkStatusColors(_ status: ZipAiDeliverableStatus) -> (Color, Color) {
        switch status {
        case .present: (palette.accentSuccess, palette.accentSuccessSoft)
        case .missingSuspected: (palette.accentDanger, palette.accentDangerSoft)
        case .needsReview: (palette.accentWarning, palette.accentWarningSoft)
        }
    }

    private func l(_ key: String) -> String { ZipArchiveAiL10n.string(key, localeCode: localeCode) }
    private func lf(_ key: String, _ args: CVarArg...) -> String {
        String(format: ZipArchiveAiL10n.string(key, localeCode: localeCode), locale: Locale(identifier: localeCode), arguments: args)
    }
}
