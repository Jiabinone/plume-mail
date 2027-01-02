import AppKit
import PlumeAppCore
import PlumeAttachmentsKit
import PlumeClient
import PlumeModels
import SwiftUI

/// Shared visual helpers for `AttachmentAiStudioCardView` and `AttachmentAiStudioSheetView`.
@MainActor
enum AttachmentAiStudioThemeHelpers {
    static func factTint(_ kind: AttachmentAiFactKind, palette: PlumePalette) -> Color {
        switch kind {
        case .amount: palette.accentSuccess
        case .date: palette.accentPrimary
        case .risk: palette.accentWarning
        case .clause: palette.accentAi
        case .party, .metric, .reference, .other: palette.inkSecondary
        }
    }

    static func factSoftBg(_ kind: AttachmentAiFactKind, palette: PlumePalette) -> Color {
        switch kind {
        case .amount: palette.accentSuccessSoft
        case .date: palette.accentPrimarySoft
        case .risk: palette.accentWarningSoft
        case .clause: palette.accentAiSoft
        case .party, .metric, .reference, .other: palette.surfaceCard
        }
    }

    static func statusPill(_ title: String, fg: Color, bg: Color) -> some View {
        Text(title)
            .plumeFont(PlumeTypography.timestamp).fontWeight(.semibold)
            .foregroundStyle(fg)
            .padding(.horizontal, 7).padding(.vertical, 2)
            .background(Capsule().fill(bg))
            .fixedSize(horizontal: true, vertical: false)
    }

    static func primaryActionButton(
        icon: String,
        title: String,
        palette: PlumePalette,
        disabled: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 11, weight: .semibold))
                Text(title).plumeFont(PlumeTypography.caption).fontWeight(.semibold)
            }
            .foregroundStyle(palette.inkOnAccent)
            .padding(.horizontal, 12).padding(.vertical, 6)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAi))
        }
        .buttonStyle(PlumePressButtonStyle()).focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
        .disabled(disabled).opacity(disabled ? 0.55 : 1)
    }

    static func secondaryActionButton(
        icon: String,
        title: String,
        palette: PlumePalette,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 10.5, weight: .medium))
                Text(title).plumeFont(PlumeTypography.caption).fontWeight(.medium)
            }
            .foregroundStyle(palette.inkPrimary)
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.surfaceSubtle))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
        .buttonStyle(PlumePressButtonStyle()).focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
    }
}

/// Compact Atelier card embedded in Attachments Hub detail view for one-click AI brief,
/// key facts preview, bilingual translation launch, and studio entry.
package struct AttachmentAiStudioCardView: View {
    package let item: IndexedAttachmentItem
    @Bindable package var store: AppStore
    package let onOpenStudio: (AttachmentAiStudioTab, Bool) -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.openSettings) private var openSettings

    @State private var brief: AttachmentAiBrief?
    @State private var isFromCache = false
    @State private var isExtracting = false
    @State private var isGenerating = false
    @State private var errorMessage: String?

    private var localeCode: String { store.effectiveLocaleCode }
    private var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode }
    private var isAiLive: Bool { store.settings.ai.enabled }
    private var canRunAi: Bool { isAiLive || isDemoActive }

    private var preferredLanguage: AttachmentAiLanguageOption {
        AttachmentAiLanguageOption.defaultFor(settingsTarget: store.settings.ai.targetLanguage, localeCode: localeCode)
    }

    private var record: AttachmentContentRecord? { store.attachmentContentRecord(for: item.id) }

    private var safetyReport: AttachmentSafetyReport {
        AttachmentSafetyAnalyzer.assess(filename: item.filename, contentType: item.contentType, sizeBytes: item.sizeBytes)
    }

    private var hasExtractedText: Bool {
        !(record?.extractedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
    }

    private var statusBadge: (title: String, tint: Color, softBg: Color) {
        if safetyReport.isHighRisk { return (l("att_ai.badge.high_risk"), palette.accentDanger, palette.accentDangerSoft) }
        if brief != nil && isFromCache { return (l("att_ai.badge.cached"), palette.accentSuccess, palette.accentSuccessSoft) }
        if isAiLive { return (l("att_ai.badge.live"), palette.accentAi, palette.accentAiSoft) }
        if isDemoActive { return (l("att_ai.badge.demo"), palette.accentPrimary, palette.accentPrimarySoft) }
        if !hasExtractedText { return (l("att_ai.badge.not_extracted"), palette.inkSecondary, palette.surfaceSubtle) }
        return (l("att_ai.badge.ai_off"), palette.inkSecondary, palette.surfaceSubtle)
    }

    package init(
        item: IndexedAttachmentItem,
        store: AppStore,
        onOpenStudio: @escaping (AttachmentAiStudioTab, Bool) -> Void
    ) {
        self.item = item
        self.store = store
        self.onOpenStudio = onOpenStudio
    }

    package var body: some View {
        let badge = statusBadge
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: PlumeMetrics.space4, leading: PlumeMetrics.space4, bottom: PlumeMetrics.space4, trailing: PlumeMetrics.space4),
            elevation: .card
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                headerRow(badge: badge)

                if safetyReport.isHighRisk {
                    Text(l("att_ai.sheet.high_risk_body"))
                        .plumeFont(PlumeTypography.caption).foregroundStyle(palette.accentDanger)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else if !canRunAi {
                    aiDisabledInlineBanner
                } else if isExtracting || isGenerating {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small).scaleEffect(0.8)
                        Text(isExtracting ? l("att_ai.card.extracting") : l("att_ai.card.generating"))
                            .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                    }
                    .padding(.vertical, 6)
                } else if let brief {
                    inlineBriefPreview(brief)
                } else {
                    emptyPromptRow
                }

                if let errorMessage {
                    HStack(spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.accentDanger)
                        Text(errorMessage).plumeFont(PlumeTypography.caption).foregroundStyle(palette.accentDanger).lineLimit(2)
                        Spacer(minLength: 4)
                        Button(l("att_ai.action.retry")) { Task { await generateBrief(forceRefresh: true) } }
                            .plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.accentPrimary).buttonStyle(.plain)
                    }
                    .padding(.horizontal, 10).padding(.vertical, 6)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentDangerSoft))
                }
            }
        }
        .task(id: item.id) { await loadCachedBrief() }
        .onChange(of: AttachmentAiStudioCacheBus.shared.briefUpdateRevision) { _, _ in
            syncBriefFromBus()
        }
    }

    private func headerRow(badge: (title: String, tint: Color, softBg: Color)) -> some View {
        HStack(spacing: PlumeMetrics.space2) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft)
                Image(systemName: "sparkles").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(palette.accentAi)
            }
            .frame(width: 24, height: 24)

            Text(l("att_ai.card.title")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkPrimary)
            AttachmentAiStudioThemeHelpers.statusPill(badge.title, fg: badge.tint, bg: badge.softBg)
            Spacer(minLength: PlumeMetrics.space2)

            if !safetyReport.isHighRisk {
                Button { onOpenStudio(.brief, false) } label: {
                    HStack(spacing: 4) {
                        Text(l("att_ai.card.open_studio")).plumeFont(PlumeTypography.caption).fontWeight(.semibold)
                        Image(systemName: "arrow.up.right").font(.system(size: 9.5, weight: .semibold))
                    }
                    .foregroundStyle(palette.accentAi)
                    .padding(.horizontal, 9).padding(.vertical, 4.5)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft))
                }
                .buttonStyle(PlumePressButtonStyle()).focusEffectDisabled().fixedSize(horizontal: true, vertical: false)
            }
        }
    }

    private var emptyPromptRow: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            Text(l("att_ai.card.subtitle"))
                .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)

            AttachmentFlowLayout(horizontalSpacing: PlumeMetrics.space2, verticalSpacing: PlumeMetrics.space2) {
                AttachmentAiStudioThemeHelpers.primaryActionButton(icon: "sparkles", title: l("att_ai.card.generate_brief"), palette: palette) {
                    Task { await generateBrief(forceRefresh: false) }
                }
                AttachmentAiStudioThemeHelpers.secondaryActionButton(icon: "character.book.closed", title: l("att_ai.card.translate"), palette: palette) {
                    Task { await extractThenOpen(.bilingual, autoTrigger: true) }
                }
                AttachmentAiStudioThemeHelpers.secondaryActionButton(icon: "bubble.left.and.text.bubble.right", title: l("att_ai.card.ask"), palette: palette) {
                    Task { await extractThenOpen(.ask, autoTrigger: false) }
                }
            }
        }
    }

    private var aiDisabledInlineBanner: some View {
        HStack(alignment: .center, spacing: PlumeMetrics.space3) {
            Text(l("att_ai.sheet.ai_disabled_body"))
                .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)

            Button {
                store.selectedSettingsTab = .ai
                openSettings()
            } label: {
                Text(l("att_ai.sheet.open_settings"))
                    .plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.accentPrimary)
                    .padding(.horizontal, 10).padding(.vertical, 5.5)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentPrimarySoft))
            }
            .buttonStyle(PlumePressButtonStyle()).focusEffectDisabled().fixedSize(horizontal: true, vertical: false)
        }
    }

    private func inlineBriefPreview(_ brief: AttachmentAiBrief) -> some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            Text(brief.tldr)
                .plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkPrimary).textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading).padding(PlumeMetrics.space3)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).fill(palette.surfaceSubtle))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).strokeBorder(palette.borderSubtle, lineWidth: 1))

            if !brief.keyFacts.isEmpty {
                AttachmentFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                    ForEach(brief.keyFacts.prefix(4)) { fact in
                        HStack(spacing: 4) {
                            Image(systemName: fact.kind.systemImage)
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(AttachmentAiStudioThemeHelpers.factTint(fact.kind, palette: palette))
                            Text("\(fact.label):").plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                            Text(fact.value).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkPrimary).lineLimit(1)
                        }
                        .padding(.horizontal, 8).padding(.vertical, 4)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                    }
                    if brief.keyFacts.count > 4 {
                        Text(lf("att_ai.card.more_facts", Int64(brief.keyFacts.count - 4)))
                            .plumeFont(PlumeTypography.timestamp).fontWeight(.medium).foregroundStyle(palette.inkTertiary)
                            .padding(.horizontal, 6).padding(.vertical, 4)
                    }
                }
            }

            if let topRisk = brief.riskHighlights.first {
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 10.5, weight: .semibold)).foregroundStyle(palette.accentWarning).padding(.top, 2)
                    Text(topRisk).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary).lineLimit(2)
                }
                .padding(.horizontal, 9).padding(.vertical, 6).frame(maxWidth: .infinity, alignment: .leading)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentWarningSoft))
            }

            AttachmentFlowLayout(horizontalSpacing: PlumeMetrics.space2, verticalSpacing: PlumeMetrics.space2) {
                AttachmentAiStudioThemeHelpers.secondaryActionButton(icon: "doc.on.doc", title: l("att_ai.card.copy_brief"), palette: palette) {
                    let md = AttachmentAiStudioEngine.exportBriefMarkdown(item: item, brief: brief, localeCode: localeCode)
                    copyToPasteboard(md, toastKey: "att_ai.toast.brief_copied")
                }
                AttachmentAiStudioThemeHelpers.secondaryActionButton(icon: "character.book.closed", title: l("att_ai.card.translate"), palette: palette) {
                    onOpenStudio(.bilingual, true)
                }
                AttachmentAiStudioThemeHelpers.secondaryActionButton(icon: "bubble.left.and.text.bubble.right", title: l("att_ai.card.ask"), palette: palette) {
                    onOpenStudio(.ask, false)
                }
                AttachmentAiStudioThemeHelpers.secondaryActionButton(icon: "arrow.clockwise", title: l("att_ai.card.regenerate"), palette: palette) {
                    Task { await generateBrief(forceRefresh: true) }
                }
            }
        }
    }

    // MARK: - Actions

    private func loadCachedBrief() async {
        brief = nil; isFromCache = false; errorMessage = nil
        let key = AttachmentAiStudioEngine.briefCacheKey(itemId: item.id, language: preferredLanguage.rawValue)
        if let busCached = AttachmentAiStudioCacheBus.shared.latestBriefByCacheKey[key],
           !(busCached.isDemoFallback && isAiLive) {
            brief = busCached; isFromCache = true
            return
        }
        if let json = try? await store.client.getTranslationCache(key: key),
           let cached = AttachmentAiStudioEngine.decodeBriefCache(json),
           !(cached.isDemoFallback && isAiLive) {
            brief = cached; isFromCache = true
        }
    }

    private func syncBriefFromBus() {
        let key = AttachmentAiStudioEngine.briefCacheKey(itemId: item.id, language: preferredLanguage.rawValue)
        if let updated = AttachmentAiStudioCacheBus.shared.latestBriefByCacheKey[key],
           !(updated.isDemoFallback && isAiLive) {
            brief = updated
            isFromCache = true
            errorMessage = nil
        }
    }

    private func ensureExtractedText() async -> String? {
        if let existing = store.attachmentContentRecord(for: item.id)?.extractedText.trimmingCharacters(in: .whitespacesAndNewlines),
           !existing.isEmpty { return existing }
        isExtracting = true
        defer { isExtracting = false }
        await store.indexAttachmentContent(for: item, force: false)
        let refreshed = store.attachmentContentRecord(for: item.id)?.extractedText.trimmingCharacters(in: .whitespacesAndNewlines)
        return (refreshed?.isEmpty == false) ? refreshed : nil
    }

    private func extractThenOpen(_ tab: AttachmentAiStudioTab, autoTrigger: Bool) async {
        errorMessage = nil
        if !hasExtractedText { _ = await ensureExtractedText() }
        onOpenStudio(tab, autoTrigger)
    }

    private func generateBrief(forceRefresh: Bool) async {
        errorMessage = nil
        let lang = preferredLanguage.rawValue
        let cacheKey = AttachmentAiStudioEngine.briefCacheKey(itemId: item.id, language: lang)

        if !forceRefresh,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           let cached = AttachmentAiStudioEngine.decodeBriefCache(cachedJson) {
            brief = cached; isFromCache = true; return
        }

        guard let extracted = await ensureExtractedText() else {
            errorMessage = l("att_ai.error.no_text"); return
        }

        isGenerating = true
        defer { isGenerating = false }

        if isAiLive {
            do {
                let instruction = AttachmentAiStudioEngine.buildBriefInstruction(item: item, extractedText: extracted, outputLanguage: lang)
                let response = try await store.client.aiDraftReply(messageId: item.messageId, instruction: instruction, outputLanguage: lang)
                let parsed = AttachmentAiStudioEngine.parseBriefResponse(response.body, outputLanguage: lang, fallbackFilename: item.filename)
                brief = parsed; isFromCache = false
                if let encoded = AttachmentAiStudioEngine.encodeBriefCache(parsed) {
                    try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
                }
                AttachmentAiStudioCacheBus.shared.publishBrief(parsed, itemId: item.id, language: lang)
            } catch {
                errorMessage = lf("att_ai.error.generic", error.localizedDescription)
            }
        } else if isDemoActive {
            let demo = AttachmentAiStudioEngine.demoBrief(for: item, extractedText: extracted, outputLanguage: lang)
            brief = demo; isFromCache = false
            if let encoded = AttachmentAiStudioEngine.encodeBriefCache(demo) {
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
            AttachmentAiStudioCacheBus.shared.publishBrief(demo, itemId: item.id, language: lang)
        }
    }

    private func copyToPasteboard(_ text: String, toastKey: String) {
        let pb = NSPasteboard.general
        pb.clearContents(); pb.setString(text, forType: .string)
        store.showActionToast(l(toastKey))
    }

    private func l(_ key: String) -> String { AttachmentAiStudioL10n.string(key, localeCode: localeCode) }
    private func lf(_ key: String, _ args: CVarArg...) -> String {
        String(format: l(key), locale: Locale(identifier: localeCode), arguments: args)
    }
}
