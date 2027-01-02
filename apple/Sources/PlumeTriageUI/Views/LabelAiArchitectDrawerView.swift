import PlumeAppCore
import PlumeModels
import PlumeTriageKit
import SwiftUI

// MARK: - Trailing 320pt AI Cross-Language Label Taxonomy Architect Drawer

package struct LabelAiArchitectDrawerView: View {
    @Bindable package var store: AppStore
    package let localeCode: String
    package let isDemoActive: Bool
    @Binding package var activeTab: LabelAiDrawerTab
    @Binding package var targetLanguage: TranslationTargetLanguage
    package let taxonomyAudit: LabelAiTaxonomyAudit?
    package let bilingualGloss: LabelAiBilingualGlossReport?
    package let isLoadingTaxonomy: Bool
    package let isLoadingBilingual: Bool
    package let errorMessage: String?
    package let onRefresh: () -> Void
    package let onClose: () -> Void
    package let onOpenMergeProposal: (LabelAiSemanticMergeProposal) -> Void
    package let onCreateSuggestedLabel: (LabelAiSuggestedNewLabel) -> Void
    package let onApplyStandardizedName: (String, String) -> Void
    package let onCopyMarkdown: () -> Void
    package let onOpenAutoTagger: () -> Void
    package let onOpenAiSettings: () -> Void

    @Environment(\.plumePalette) private var palette

    private func l(_ key: String) -> String {
        LabelAiTaxonomyL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        String(format: l(key), locale: Locale(identifier: localeCode), arguments: args)
    }

    private var isLoadingActiveTab: Bool {
        activeTab == .taxonomy ? isLoadingTaxonomy : isLoadingBilingual
    }

    package var body: some View {
        HStack(spacing: 0) {
            Rectangle()
                .fill(palette.borderSubtle)
                .frame(width: 1)

            VStack(spacing: 0) {
                drawerHeader
                Rectangle().fill(palette.borderSubtle).frame(height: 1)
                controlsBar
                Rectangle().fill(palette.borderSubtle).frame(height: 1)

                ScrollView {
                    VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                        if !isDemoActive && !store.settings.ai.enabled {
                            aiDisabledBanner
                        }

                        if let errorMessage, !errorMessage.isEmpty {
                            errorBanner(errorMessage)
                        }

                        if store.labels.isEmpty {
                            emptyLabelsNotice
                        } else if activeTab == .taxonomy {
                            taxonomyTabContent
                        } else {
                            bilingualTabContent
                        }
                    }
                    .padding(PlumeMetrics.space3)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                Rectangle().fill(palette.borderSubtle).frame(height: 1)
                stickyFooter
            }
            .frame(width: 319)
            .background(palette.canvasList)
        }
        .frame(width: 320)
    }

    // MARK: - Header & Controls

    private var drawerHeader: some View {
        HStack(spacing: PlumeMetrics.space2) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(palette.accentAiSoft)
                Image(systemName: "sparkles")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 26, height: 26)

            VStack(alignment: .leading, spacing: 1) {
                Text(l("labels_ai.drawer.title"))
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                Text(l("labels_ai.drawer.subtitle"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            if let badge = activeSourceBadge {
                badgePill(text: badge.label, fg: badge.fg, bg: badge.bg)
            }

            PlumeIconButton(
                systemImage: "arrow.clockwise",
                size: 24,
                iconSize: 11,
                helpText: l("labels_ai.drawer.refresh"),
                action: onRefresh
            )
            .disabled(isLoadingActiveTab || store.labels.isEmpty)
            .focusEffectDisabled()

            PlumeIconButton(
                systemImage: "xmark",
                size: 24,
                iconSize: 10.5,
                helpText: l("labels_ai.drawer.close"),
                action: onClose
            )
            .focusEffectDisabled()
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, 10)
        .background(palette.canvasList)
    }

    private var controlsBar: some View {
        VStack(spacing: PlumeMetrics.space2) {
            Picker("", selection: $activeTab) {
                ForEach(LabelAiDrawerTab.allCases) { tab in
                    Text(tab.localizedTitle(localeCode: localeCode)).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            HStack(spacing: PlumeMetrics.space2) {
                Text(l("labels_ai.drawer.lang_label"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)

                Spacer(minLength: 4)

                Picker("", selection: $targetLanguage) {
                    ForEach(TranslationTargetLanguage.allCases) { lang in
                        Text(lang.nativeName).tag(lang)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .controlSize(.small)
                .focusEffectDisabled()
            }
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, PlumeMetrics.space2)
        .background(palette.canvasDetail.opacity(0.65))
    }

    // MARK: - Taxonomy Tab

    @ViewBuilder
    private var taxonomyTabContent: some View {
        if isLoadingTaxonomy && taxonomyAudit == nil {
            loadingCard(l("labels_ai.loading.taxonomy"))
        } else if let audit = taxonomyAudit {
            healthScoreCard(audit)
            mergeProposalsSection(audit)
            suggestedLabelsSection(audit)
        } else {
            loadingCard(l("labels_ai.loading.taxonomy"))
        }
    }

    private func healthScoreCard(_ audit: LabelAiTaxonomyAudit) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        let scoreTint: Color = audit.healthScore >= 85
            ? palette.accentSuccess
            : (audit.healthScore >= 65 ? palette.accentPrimary : palette.accentWarning)

        return VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: PlumeMetrics.space2) {
                Text(l("labels_ai.taxonomy.score_label"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkSecondary)
                Spacer(minLength: 4)
                Text(lf("labels_ai.taxonomy.score_value", Int64(audit.healthScore)))
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(scoreTint)
                    .monospacedDigit()
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(palette.surfaceSubtle)
                    Capsule()
                        .fill(scoreTint)
                        .frame(width: max(8, geo.size.width * CGFloat(audit.healthScore) / 100.0))
                }
            }
            .frame(height: 6)

            Text(audit.executiveSummary)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(PlumeMetrics.space3)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func mergeProposalsSection(_ audit: LabelAiTaxonomyAudit) -> some View {
        let labelById = Dictionary(uniqueKeysWithValues: store.labels.map { ($0.id, $0) })
        return VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            Text(lf("labels_ai.taxonomy.merges_title", Int64(audit.mergeProposals.count)))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkSecondary)

            if audit.mergeProposals.isEmpty {
                emptySectionHint(l("labels_ai.taxonomy.merges_empty"), icon: "checkmark.circle.fill", tint: palette.accentSuccess)
            } else {
                ForEach(audit.mergeProposals) { proposal in
                    let targetLabel = labelById[proposal.targetLabelId]
                    let sourceLabels = proposal.sourceLabelIds.compactMap { labelById[$0] }
                    let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)

                    VStack(alignment: .leading, spacing: 7) {
                        HStack(spacing: 4) {
                            ForEach(sourceLabels) { src in
                                MailLabelPillView(label: src, compact: true)
                            }
                            Image(systemName: "arrow.right")
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(palette.inkTertiary)
                            if let targetLabel {
                                MailLabelPillView(label: targetLabel, compact: true)
                            }
                        }

                        Text(proposal.rationale)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)

                        HStack(spacing: PlumeMetrics.space2) {
                            badgePill(
                                text: lf("labels_ai.taxonomy.confidence_pct", Int64(proposal.confidence)),
                                fg: palette.accentAi,
                                bg: palette.accentAiSoft
                            )
                            Spacer(minLength: 4)
                            Button {
                                onOpenMergeProposal(proposal)
                            } label: {
                                Label(l("labels_ai.taxonomy.merge_action"), systemImage: "arrow.triangle.merge")
                            }
                            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                            .focusEffectDisabled()
                            .disabled(store.isLabelManagerBusy || targetLabel == nil || sourceLabels.isEmpty)
                        }
                    }
                    .padding(PlumeMetrics.space2 + 2)
                    .background(shape.fill(palette.surfaceCard))
                    .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
                }
            }
        }
    }

    private func suggestedLabelsSection(_ audit: LabelAiTaxonomyAudit) -> some View {
        let existingNames = Set(store.labels.map { $0.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() })
        return VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            Text(lf("labels_ai.taxonomy.suggested_title", Int64(audit.suggestedLabels.count)))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkSecondary)

            if audit.suggestedLabels.isEmpty {
                emptySectionHint(l("labels_ai.taxonomy.suggested_empty"), icon: "sparkles", tint: palette.accentAi)
            } else {
                ForEach(audit.suggestedLabels) { suggestion in
                    let alreadyAdded = existingNames.contains(
                        suggestion.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                    )
                    let tint = plumeLabelColor(suggestion.color, palette: palette)
                    let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)

                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 6) {
                            Circle()
                                .fill(tint)
                                .frame(width: 8, height: 8)
                            Text(suggestion.name)
                                .plumeFont(PlumeTypography.callout)
                                .fontWeight(.semibold)
                                .foregroundStyle(palette.inkPrimary)
                                .lineLimit(1)
                            Spacer(minLength: 4)
                            if suggestion.sampleMessageCount > 0 {
                                Text(lf("labels_ai.taxonomy.sample_msgs", Int64(suggestion.sampleMessageCount)))
                                    .plumeFont(PlumeTypography.timestamp)
                                    .foregroundStyle(palette.inkTertiary)
                            }
                        }

                        Text(suggestion.rationale)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)

                        HStack {
                            Spacer(minLength: 0)
                            if alreadyAdded {
                                badgePill(
                                    text: l("labels_ai.taxonomy.created_badge"),
                                    fg: palette.accentSuccess,
                                    bg: palette.accentSuccessSoft
                                )
                            } else {
                                Button {
                                    onCreateSuggestedLabel(suggestion)
                                } label: {
                                    Label(l("labels_ai.taxonomy.create_action"), systemImage: "plus")
                                }
                                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                                .focusEffectDisabled()
                                .disabled(store.isLabelManagerBusy)
                            }
                        }
                    }
                    .padding(PlumeMetrics.space2 + 2)
                    .background(shape.fill(palette.surfaceCard))
                    .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
                }
            }
        }
    }

    // MARK: - Bilingual Tab

    @ViewBuilder
    private var bilingualTabContent: some View {
        if isLoadingBilingual && bilingualGloss == nil {
            loadingCard(l("labels_ai.loading.bilingual"))
        } else if let report = bilingualGloss {
            if report.glossaryAppliedCount > 0 {
                HStack(spacing: 6) {
                    Image(systemName: "book.closed.fill")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(palette.accentPrimary)
                    Text(lf("labels_ai.bilingual.glossary_badge", Int64(report.glossaryAppliedCount)))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                    Spacer(minLength: 0)
                }
            }

            if report.entries.isEmpty {
                emptySectionHint(l("labels_ai.bilingual.empty"), icon: "globe", tint: palette.inkSecondary)
            } else {
                ForEach(report.entries) { entry in
                    bilingualEntryCard(entry, targetLanguage: report.resolvedTargetLanguage)
                }
            }
        } else {
            loadingCard(l("labels_ai.loading.bilingual"))
        }
    }

    private func bilingualEntryCard(
        _ entry: LabelAiBilingualEntry,
        targetLanguage: TranslationTargetLanguage
    ) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        let tint = plumeLabelColor(entry.color, palette: palette)

        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Circle()
                    .fill(tint)
                    .frame(width: 8, height: 8)
                Text(entry.originalName)
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                Spacer(minLength: 4)
                Text(lf("labels_ai.bilingual.msg_count", entry.messageCount))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
            }

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(lf("labels_ai.bilingual.gloss_label", targetLanguage.nativeName))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                Text(entry.translatedGloss)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if entry.needsNormalization,
               !entry.standardizedName.isEmpty,
               entry.standardizedName != entry.originalName {
                HStack(spacing: 6) {
                    Text("\(l("labels_ai.bilingual.standard_label")) \(entry.standardizedName)")
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.accentAi)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Button(l("labels_ai.bilingual.rename_action")) {
                        onApplyStandardizedName(entry.labelId, entry.standardizedName)
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    .focusEffectDisabled()
                    .disabled(store.isLabelManagerBusy)
                }
            }
        }
        .padding(PlumeMetrics.space2 + 2)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Sticky Footer & Banners

    private var stickyFooter: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Button(action: onCopyMarkdown) {
                Label(l("labels_ai.footer.copy_guide"), systemImage: "doc.on.doc")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .focusEffectDisabled()
            .disabled(store.labels.isEmpty)

            Button(action: onOpenAutoTagger) {
                Label(l("labels_ai.footer.autotag_inbox"), systemImage: "sparkles")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .focusEffectDisabled()
            .disabled(store.labels.isEmpty)
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, 10)
        .background(palette.canvasList)
    }

    private var aiDisabledBanner: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "sparkles")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
                Text(l("labels_ai.disabled.title"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
            }
            Text(l("labels_ai.disabled.body"))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Button(l("labels_ai.disabled.cta"), action: onOpenAiSettings)
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .focusEffectDisabled()
        }
        .padding(PlumeMetrics.space2 + 2)
        .background(shape.fill(palette.accentAiSoft))
        .overlay(shape.strokeBorder(palette.accentAi.opacity(0.24), lineWidth: 1))
    }

    private func errorBanner(_ message: String) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return HStack(spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(palette.accentDanger)
            Text(message)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(PlumeMetrics.space2 + 2)
        .background(shape.fill(palette.accentDangerSoft))
        .overlay(shape.strokeBorder(palette.accentDanger.opacity(0.24), lineWidth: 1))
    }

    private var emptyLabelsNotice: some View {
        emptySectionHint(l("labels_ai.empty.labels"), icon: "tag", tint: palette.inkTertiary)
    }

    private func emptySectionHint(_ text: String, icon: String, tint: Color) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(tint)
            Text(text)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(PlumeMetrics.space2 + 2)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func loadingCard(_ text: String) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return HStack(spacing: 8) {
            ProgressView().controlSize(.small)
            Text(text)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(PlumeMetrics.space3)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private var activeSourceBadge: (label: String, fg: Color, bg: Color)? {
        if activeTab == .taxonomy, let audit = taxonomyAudit {
            return resolveSourceBadge(isDemo: audit.isDemo, isHeuristic: audit.isHeuristic, fromCache: audit.fromCache)
        }
        if activeTab == .bilingual, let gloss = bilingualGloss {
            return resolveSourceBadge(isDemo: gloss.isDemo, isHeuristic: gloss.isHeuristic, fromCache: gloss.fromCache)
        }
        return nil
    }

    private func resolveSourceBadge(
        isDemo: Bool,
        isHeuristic: Bool,
        fromCache: Bool
    ) -> (label: String, fg: Color, bg: Color) {
        if fromCache {
            return (l("labels_ai.badge.cached"), palette.inkSecondary, palette.surfaceSubtle)
        }
        if isDemo {
            return (l("labels_ai.badge.demo"), palette.accentAi, palette.accentAiSoft)
        }
        if isHeuristic {
            return (l("labels_ai.badge.heuristic"), palette.accentWarning, palette.accentWarningSoft)
        }
        return (l("labels_ai.badge.live"), palette.accentSuccess, palette.accentSuccessSoft)
    }

    private func badgePill(text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .plumeFont(PlumeTypography.timestamp)
            .fontWeight(.semibold)
            .foregroundStyle(fg)
            .lineLimit(1)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Capsule().fill(bg))
            .fixedSize(horizontal: true, vertical: false)
    }
}
