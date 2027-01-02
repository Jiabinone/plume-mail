import AppKit
import PlumeAppCore
import PlumeComposeKit
import PlumeModels
import SwiftUI

/// `700×560` Atelier modal studio for Compose Outbound Link AI Bilingual Pre-Send Auditing,
/// external recipient access-wall remediation, and back-translated Reference Links card authoring.
package struct ComposeLinkAiStudioSheetView: View {
    private enum StudioTab: String, CaseIterable, Identifiable {
        case audit
        case guide
        var id: String { rawValue }
    }

    package let store: AppStore?
    package let baseline: ComposeLinkAiAuditReport
    package let localeCode: String
    package let isDemoMode: Bool
    @Binding package var auditorState: ComposeLinkAiAuditorViewState

    package let onRefreshAudit: () -> Void
    package let onGuideSettingsChanged: () -> Void
    package let onRefreshBackTranslation: () -> Void
    package let onReplaceLink: (String, String) -> Void
    package let onRemoveLink: (String) -> Void
    package let onCleanOnly: () -> Void
    package let onCleanAndInsertGuide: (String, Bool) -> Void
    package let onLoadDemoDraft: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette

    @State private var selectedTab: StudioTab = .audit
    @State private var copiedItemId: String? = nil
    @State private var copiedFooterFeedback: Bool = false
    @State private var copyTask: Task<Void, Never>? = nil

    package init(
        store: AppStore?,
        baseline: ComposeLinkAiAuditReport,
        localeCode: String,
        isDemoMode: Bool,
        auditorState: Binding<ComposeLinkAiAuditorViewState>,
        onRefreshAudit: @escaping () -> Void,
        onGuideSettingsChanged: @escaping () -> Void,
        onRefreshBackTranslation: @escaping () -> Void,
        onReplaceLink: @escaping (String, String) -> Void,
        onRemoveLink: @escaping (String) -> Void,
        onCleanOnly: @escaping () -> Void,
        onCleanAndInsertGuide: @escaping (String, Bool) -> Void,
        onLoadDemoDraft: @escaping () -> Void
    ) {
        self.store = store
        self.baseline = baseline
        self.localeCode = localeCode
        self.isDemoMode = isDemoMode
        self._auditorState = auditorState
        self.onRefreshAudit = onRefreshAudit
        self.onGuideSettingsChanged = onGuideSettingsChanged
        self.onRefreshBackTranslation = onRefreshBackTranslation
        self.onReplaceLink = onReplaceLink
        self.onRemoveLink = onRemoveLink
        self.onCleanOnly = onCleanOnly
        self.onCleanAndInsertGuide = onCleanAndInsertGuide
        self.onLoadDemoDraft = onLoadDemoDraft
    }

    private var activeReport: ComposeLinkAiAuditReport {
        auditorState.report ?? baseline
    }

    private var isAiEnabled: Bool { store?.settings.ai.enabled ?? false }
    private var isLocalEndpoint: Bool { store?.settings.ai.isLocalEndpoint ?? false }
    private var endpointHost: String { store?.settings.ai.endpointDisplayHost ?? "AI" }
    private var isCloudBlockedByPrivacy: Bool {
        (store?.composeTranslateLocalOnly ?? false) && isAiEnabled && !isLocalEndpoint
    }

    private func l(_ key: String) -> String {
        ComposeLinkAiL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        String(format: l(key), locale: Locale(identifier: localeCode), arguments: args)
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)
            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    statusBanners
                    tabPickerRow
                    if selectedTab == .audit {
                        auditTabContent
                    } else {
                        guideTabContent
                    }
                }
                .padding(PlumeMetrics.space4)
            }
            .background(palette.canvasDetail)
            SettingsFooterBar { footerContent }
        }
        .frame(width: 700, height: 560)
        .background(palette.canvasDetail)
        .onAppear {
            if auditorState.editedGuideText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                auditorState.syncEditableGuide(from: activeReport)
            }
            onRefreshAudit()
        }
        .onDisappear {
            copyTask?.cancel()
            copyTask = nil
        }
    }

    // MARK: - Header & Banners

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space2 + 2) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.24), lineWidth: 1)
                Image(systemName: activeReport.verdict.sfSymbol)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(verdictColor)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(l("compose_link_ai.sheet.title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                    pillBadge(
                        activeReport.verdict.localizedTitle(localeCode: localeCode),
                        fg: verdictColor,
                        bg: verdictSoftBg
                    )
                }
                Text(l("compose_link_ai.sheet.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            provenanceBadges

            Button {
                onRefreshAudit()
            } label: {
                HStack(spacing: 4) {
                    if auditorState.isAuditing {
                        ProgressView().controlSize(.mini)
                        Text(l("compose_link_ai.sheet.auditing"))
                    } else {
                        Image(systemName: "arrow.clockwise").font(.system(size: 10.5, weight: .semibold))
                        Text(l("compose_link_ai.sheet.refresh"))
                    }
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(auditorState.isAuditing || activeReport.items.isEmpty)

            Button(l("compose_link_ai.sheet.done")) { dismiss() }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .focusEffectDisabled()
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasList)
    }

    private var verdictColor: Color {
        switch activeReport.verdict {
        case .ready: return palette.accentSuccess
        case .caution: return palette.accentWarning
        case .block: return palette.accentDanger
        }
    }

    private var verdictSoftBg: Color {
        switch activeReport.verdict {
        case .ready: return palette.accentSuccessSoft
        case .caution: return palette.accentWarningSoft
        case .block: return palette.accentDangerSoft
        }
    }

    @ViewBuilder
    private var provenanceBadges: some View {
        HStack(spacing: 4) {
            if activeReport.isFromCache {
                pillBadge(l("compose_link_ai.sheet.badge_cached"), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
            }
            if activeReport.source == .ai && isAiEnabled && !isCloudBlockedByPrivacy {
                let text = isLocalEndpoint
                    ? lf("compose_link_ai.sheet.badge_live_local_fmt", endpointHost)
                    : lf("compose_link_ai.sheet.badge_live_cloud_fmt", endpointHost)
                pillBadge(
                    text,
                    fg: isLocalEndpoint ? palette.accentSuccess : palette.accentPrimary,
                    bg: isLocalEndpoint ? palette.accentSuccessSoft : palette.accentPrimarySoft
                )
            } else if isDemoMode {
                pillBadge(l("compose_link_ai.sheet.badge_demo"), fg: palette.accentAi, bg: palette.accentAiSoft)
            } else {
                pillBadge(l("compose_link_ai.sheet.badge_fallback"), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
            }
        }
    }

    @ViewBuilder
    private var statusBanners: some View {
        if isCloudBlockedByPrivacy {
            bannerView(
                icon: "lock.shield",
                tint: palette.accentWarning,
                bg: palette.accentWarningSoft,
                title: l("compose_link_ai.banner.privacy_title"),
                subtitle: l("compose_link_ai.banner.privacy_subtitle")
            )
        } else if !isAiEnabled && !isDemoMode {
            bannerView(
                icon: "sparkles.rectangle.stack",
                tint: palette.accentWarning,
                bg: palette.accentWarningSoft,
                title: l("compose_link_ai.banner.disabled_title"),
                subtitle: l("compose_link_ai.banner.disabled_subtitle")
            )
        }
        if let err = auditorState.errorMessage, !err.isEmpty {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 11.5))
                    .foregroundStyle(palette.accentWarning)
                Text(lf("compose_link_ai.error_fmt", err))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(2)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentWarningSoft))
        }
    }

    private func bannerView(icon: String, tint: Color, bg: Color, title: String, subtitle: String) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return HStack(spacing: PlumeMetrics.space3) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(tint)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                Text(subtitle)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
            }
            Spacer(minLength: PlumeMetrics.space2)
            if store != nil {
                Button(l("compose_link_ai.banner.open_settings")) {
                    store?.selectedSettingsTab = .ai
                    dismiss()
                    openSettings()
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            }
        }
        .padding(PlumeMetrics.space3)
        .background(shape.fill(bg.opacity(0.65)))
        .overlay(shape.strokeBorder(tint.opacity(0.32), lineWidth: 1))
    }

    private var tabPickerRow: some View {
        Picker("", selection: $selectedTab) {
            Text("\(l("compose_link_ai.tab.audit")) (\(activeReport.items.count))").tag(StudioTab.audit)
            Text(l("compose_link_ai.tab.guide")).tag(StudioTab.guide)
        }
        .pickerStyle(.segmented)
    }

    // MARK: - Tab 1: Risk & External Access Audit

    private var auditTabContent: some View {
        let cardShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Image(systemName: activeReport.hasExternalRecipients ? "person.2.badge.gearshape" : "building.2")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(activeReport.hasExternalRecipients ? palette.accentWarning : palette.accentPrimary)
                    Text(l(activeReport.hasExternalRecipients ? "compose_link_ai.audit.audience_external" : "compose_link_ai.audit.audience_internal"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                    Spacer(minLength: 0)
                    if activeReport.glossaryAppliedCount > 0 {
                        pillBadge(
                            lf("compose_link_ai.audit.glossary_fmt", Int64(activeReport.glossaryAppliedCount)),
                            fg: palette.accentAi,
                            bg: palette.accentAiSoft
                        )
                    }
                }
                if !activeReport.summary.isEmpty {
                    Text(activeReport.summary)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkPrimary)
                }
                if !activeReport.secondarySummary.isEmpty {
                    Text(activeReport.secondarySummary)
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                }
            }
            .padding(PlumeMetrics.space3)
            .background(cardShape.fill(palette.surfaceCard))
            .overlay(cardShape.strokeBorder(palette.borderSubtle, lineWidth: 1))

            if activeReport.items.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text(l("compose_link_ai.audit.empty_title"))
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                    Text(l("compose_link_ai.audit.empty_subtitle"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                    if isDemoMode {
                        Button(l("compose_link_ai.audit.load_demo")) {
                            onLoadDemoDraft()
                        }
                        .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                    }
                }
                .padding(PlumeMetrics.space4)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(cardShape.fill(palette.surfaceCard))
                .overlay(cardShape.strokeBorder(palette.borderSubtle, lineWidth: 1))
            } else {
                ForEach(activeReport.items) { item in
                    auditItemCard(item)
                }
            }
        }
    }

    private func auditItemCard(_ item: ComposeLinkAiItemAssessment) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        let sevColor: Color = switch item.severity {
        case .high: palette.accentDanger
        case .medium: palette.accentWarning
        case .low: palette.accentPrimary
        }
        let isCopied = copiedItemId == item.id

        return VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Text(item.host)
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                if let platform = item.platformName {
                    pillBadge(platform, fg: palette.accentAi, bg: palette.accentAiSoft)
                }
                if item.occurrenceCount > 1 {
                    pillBadge("×\(item.occurrenceCount)", fg: palette.inkSecondary, bg: palette.surfaceSubtle)
                }
                Spacer(minLength: 0)
                ForEach(item.hazards, id: \.self) { hazard in
                    let hColor: Color = switch hazard.defaultSeverity {
                    case .high: palette.accentDanger
                    case .medium: palette.accentWarning
                    case .low: palette.accentPrimary
                    }
                    pillBadge(
                        hazard.localizedTitle(localeCode: localeCode),
                        fg: hColor,
                        bg: hColor.opacity(palette.isDark ? 0.22 : 0.14)
                    )
                }
            }

            urlDiffLine(labelKey: "compose_link_ai.audit.before", url: item.rawUrl, tint: item.hasTrackingDiff ? palette.inkTertiary : palette.inkSecondary, strike: item.hasTrackingDiff)
            if item.hasTrackingDiff {
                urlDiffLine(labelKey: "compose_link_ai.audit.after", url: item.cleanUrl, tint: palette.accentSuccess, strike: false)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text("\(l("compose_link_ai.audit.access_note")): \(item.accessNote)")
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                Text("\(l("compose_link_ai.audit.recommendation")): \(item.recommendation)")
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(sevColor)
            }

            HStack(spacing: PlumeMetrics.space1 + 2) {
                if item.hasTrackingDiff {
                    Button(l("compose_link_ai.audit.action.clean_url")) {
                        onReplaceLink(item.rawUrl, item.cleanUrl)
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                }
                if !item.secretParamNames.isEmpty {
                    let stripped = ComposeLinkAiEngine.stripSecretAndTrackingParams(from: item.rawUrl)
                    if stripped != item.rawUrl {
                        Button(l("compose_link_ai.audit.action.strip_secrets")) {
                            onReplaceLink(item.rawUrl, stripped)
                        }
                        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    }
                }
                if item.hasBlockingHazard {
                    Button(l("compose_link_ai.audit.action.remove_link")) {
                        onRemoveLink(item.rawUrl)
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .destructive, compact: true))
                }
                Spacer(minLength: 0)
                Button(l(isCopied ? "compose_link_ai.audit.action.copied" : "compose_link_ai.audit.action.copy_clean")) {
                    copyTextToPasteboard(item.cleanUrl, itemId: item.id)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }
        }
        .padding(PlumeMetrics.space3)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(sevColor.opacity(item.hazards.isEmpty ? 0.14 : 0.28), lineWidth: 1))
    }

    private func urlDiffLine(labelKey: String, url: String, tint: Color, strike: Bool) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Text(l(labelKey))
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.medium)
                .foregroundStyle(palette.inkTertiary)
                .frame(width: 48, alignment: .leading)
            Text(url)
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(tint)
                .strikethrough(strike, color: palette.inkTertiary)
                .lineLimit(2)
                .truncationMode(.middle)
                .textSelection(.enabled)
        }
    }

    // MARK: - Tab 2: Bilingual Reference Guide

    private var guideTabContent: some View {
        let cardShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        let uiLang: TranslationTargetLanguage = AppLanguage.from(code: localeCode) == .zhHans ? .zhHans : .en
        let isSameLanguage = auditorState.selectedTargetLanguage == uiLang

        return VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            HStack(spacing: PlumeMetrics.space2) {
                Picker(l("compose_link_ai.guide.target_lang"), selection: $auditorState.selectedTargetLanguage) {
                    ForEach(TranslationTargetLanguage.allCases) { lang in
                        Text(lang.nativeName).tag(lang)
                    }
                }
                .frame(width: 175)
                .onChange(of: auditorState.selectedTargetLanguage) { _, _ in onGuideSettingsChanged() }

                Picker(l("compose_link_ai.guide.tone"), selection: $auditorState.selectedTone) {
                    ForEach(ComposeLinkAiGuideTone.allCases) { tone in
                        Text(tone.localizedTitle(localeCode: localeCode)).tag(tone)
                    }
                }
                .frame(width: 165)
                .onChange(of: auditorState.selectedTone) { _, _ in onGuideSettingsChanged() }

                Picker("", selection: $auditorState.useMarkdown) {
                    Text(l("compose_link_ai.guide.format_markdown")).tag(true)
                    Text(l("compose_link_ai.guide.format_plain")).tag(false)
                }
                .pickerStyle(.segmented)
                .frame(width: 155)
                .onChange(of: auditorState.useMarkdown) { _, useMd in
                    auditorState.editedGuideText = useMd
                        ? activeReport.suggestedGuideMarkdown
                        : activeReport.suggestedGuidePlainText
                }

                Spacer(minLength: 0)

                Button(l("compose_link_ai.guide.regenerate")) {
                    onGuideSettingsChanged()
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }

            HStack(alignment: .top, spacing: PlumeMetrics.space3) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(l("compose_link_ai.guide.editor_title"))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.inkPrimary)
                        Spacer()
                        pillBadge(auditorState.selectedTargetLanguage.nativeName, fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                        Text(lf("compose_link_ai.guide.char_fmt", Int64(auditorState.editedGuideText.count)))
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkTertiary)
                    }
                    TextEditor(text: $auditorState.editedGuideText)
                        .font(PlumeTypography.body.font)
                        .foregroundStyle(palette.inkPrimary)
                        .scrollContentBackground(.hidden)
                        .padding(6)
                        .frame(minHeight: 220, maxHeight: 265)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                }
                .padding(PlumeMetrics.space3)
                .frame(maxWidth: .infinity)
                .background(cardShape.fill(palette.surfaceCard))
                .overlay(cardShape.strokeBorder(palette.borderSubtle, lineWidth: 1))

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(palette.accentAi)
                        Text(l("compose_link_ai.guide.back_title"))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.inkPrimary)
                        Spacer()
                        Button {
                            onRefreshBackTranslation()
                        } label: {
                            HStack(spacing: 3) {
                                if auditorState.isBackTranslating {
                                    ProgressView().controlSize(.mini)
                                } else {
                                    Image(systemName: "arrow.clockwise").font(.system(size: 10, weight: .semibold))
                                }
                                Text(l("compose_link_ai.guide.back_refresh"))
                            }
                        }
                        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                        .disabled(auditorState.isBackTranslating || isSameLanguage || auditorState.editedGuideText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }

                    ScrollView(.vertical, showsIndicators: true) {
                        if auditorState.isBackTranslating {
                            HStack(spacing: 6) {
                                ProgressView().controlSize(.mini)
                                Text(l("compose_link_ai.guide.back_loading"))
                                    .plumeFont(PlumeTypography.caption)
                                    .foregroundStyle(palette.inkSecondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(8)
                        } else if isSameLanguage {
                            Text(l("compose_link_ai.guide.back_same_lang"))
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(palette.inkSecondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(8)
                        } else {
                            Text(auditorState.editedBackTranslation)
                                .plumeFont(PlumeTypography.body)
                                .foregroundStyle(palette.inkPrimary)
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(8)
                        }
                    }
                    .frame(minHeight: 220, maxHeight: 265)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                }
                .padding(PlumeMetrics.space3)
                .frame(maxWidth: .infinity)
                .background(cardShape.fill(palette.surfaceCard))
                .overlay(cardShape.strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
        }
    }

    // MARK: - Footer

    private var footerContent: some View {
        let guideText = auditorState.editedGuideText.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanLinksList = activeReport.items
            .filter(\.isSafeForRecipientGuide)
            .map(\.cleanUrl)
            .joined(separator: "\n")

        return HStack(spacing: PlumeMetrics.space2) {
            if copiedFooterFeedback {
                Label(l("compose_link_ai.footer.copied"), systemImage: "checkmark.circle.fill")
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.accentSuccess)
            }
            Spacer(minLength: PlumeMetrics.space1)

            Button(l("compose_link_ai.footer.copy_clean_links")) {
                copyTextToPasteboard(cleanLinksList, itemId: nil)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: false))
            .disabled(cleanLinksList.isEmpty)

            Button(l("compose_link_ai.footer.copy_guide")) {
                copyTextToPasteboard(guideText, itemId: nil)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: false))
            .disabled(guideText.isEmpty)

            Button(l("compose_link_ai.footer.clean_only")) {
                onCleanOnly()
                dismiss()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: false))
            .disabled(activeReport.trackedCount == 0)

            Button {
                onCleanAndInsertGuide(guideText, auditorState.useMarkdown)
                dismiss()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "checkmark.circle.fill").font(.system(size: 11.5, weight: .semibold))
                    Text(l("compose_link_ai.footer.clean_and_insert"))
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: false))
            .disabled(guideText.isEmpty && activeReport.trackedCount == 0)
        }
    }

    private func copyTextToPasteboard(_ text: String, itemId: String?) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(trimmed, forType: .string)
        if let itemId {
            copiedItemId = itemId
        } else {
            copiedFooterFeedback = true
        }
        copyTask?.cancel()
        copyTask = Task {
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            copiedItemId = nil
            copiedFooterFeedback = false
        }
    }

    private func pillBadge(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .plumeFont(PlumeTypography.timestamp)
            .fontWeight(.semibold)
            .foregroundStyle(fg)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Capsule(style: .continuous).fill(bg))
            .lineLimit(1)
            .fixedSize()
    }
}
