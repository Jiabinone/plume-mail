import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// 780×640 Atelier forensic sheet for zero-network bilingual link clearance,
/// query-parameter PII/tracker decoding, and cross-language sender verification drafting.
package struct LinkInspectorAiAuditSheetView: View {
    package let summary: MessageLinkAuditSummary
    package let subject: String
    package let senderAddress: String
    package let bodyExcerpt: String
    package let messageId: String
    package let localeCode: String
    package let store: AppStore?
    package let onOpenVerificationCompose: ((String, String) -> Void)?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @Environment(\.openWindow) private var openWindow
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var targetLanguage: TranslationTargetLanguage
    @State private var bilingualMode: Bool = true
    @State private var flaggedOnly: Bool = false
    @State private var report: LinkAuditBilingualReport
    @State private var isAuditing: Bool = false
    @State private var auditError: String? = nil
    @State private var auditTask: Task<Void, Never>? = nil

    @State private var unlockedRiskyCopyIds: Set<String> = []
    @State private var copiedTag: String? = nil
    @State private var copyResetTask: Task<Void, Never>? = nil

    @State private var replyLabExpanded: Bool = true
    @State private var replyTone: LinkVerificationReplyTone = .politeVendorCheck
    @State private var recipientLanguageOverride: TranslationTargetLanguage? = nil
    @State private var replySubject: String = ""
    @State private var replyBody: String = ""
    @State private var replyBackTranslation: String = ""
    @State private var replyFactGuard: LinkFactGuardReport? = nil
    @State private var isGeneratingReply: Bool = false
    @State private var replyTask: Task<Void, Never>? = nil

    package init(
        summary: MessageLinkAuditSummary,
        subject: String,
        senderAddress: String,
        bodyExcerpt: String,
        messageId: String,
        localeCode: String,
        store: AppStore? = nil,
        onOpenVerificationCompose: ((String, String) -> Void)? = nil
    ) {
        self.summary = summary
        self.subject = subject
        self.senderAddress = senderAddress
        self.bodyExcerpt = bodyExcerpt
        self.messageId = messageId
        self.localeCode = localeCode
        self.store = store
        self.onOpenVerificationCompose = onOpenVerificationCompose

        let initialLang = TranslationTargetLanguage.from(code: localeCode)
        let demoActive = (store?.isDemoMode ?? false)
            || (store?.launchDemoMode ?? false)
            || CommandLine.arguments.contains("--demo")
        let baseline = LinkInspectorAiEngine.buildLocalBaselineReport(
            summary: summary, subject: subject, senderAddress: senderAddress,
            bodyExcerpt: bodyExcerpt, localeCode: localeCode,
            targetLanguage: initialLang, isDemo: demoActive
        )
        self._targetLanguage = State(initialValue: initialLang)
        self._report = State(initialValue: baseline)
        self._replyLabExpanded = State(initialValue: baseline.riskyLinkCount > 0 || demoActive)
    }

    private var isAiLive: Bool { store?.settings.ai.enabled ?? false }
    private var isDemoActive: Bool {
        (store?.isDemoMode ?? false) || (store?.launchDemoMode ?? false) || CommandLine.arguments.contains("--demo")
    }
    private var nativeLanguage: TranslationTargetLanguage { TranslationTargetLanguage.from(code: localeCode) }
    private var autoDetectedSenderLanguage: TranslationTargetLanguage {
        LinkInspectorAiEngine.detectLanguage(subject: subject, bodyExcerpt: bodyExcerpt)
    }
    private var effectiveRecipientLanguage: TranslationTargetLanguage {
        recipientLanguageOverride ?? autoDetectedSenderLanguage
    }
    private var displayedItems: [LinkAiItemAudit] {
        flaggedOnly ? report.items.filter { $0.verdict != .safe } : report.items
    }
    private func s(_ key: String) -> String { LinkInspectorAiL10n.string(key, localeCode: localeCode) }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)
            summaryControlsBar
            Divider().overlay(palette.borderSubtle)

            if !isAiLive && !isDemoActive {
                aiDisabledBanner
                Divider().overlay(palette.borderSubtle)
            }

            linksScrollSection
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            Divider().overlay(palette.borderSubtle)
            verificationReplyLabSection
        }
        .frame(width: 780, height: 640)
        .background(palette.canvasDetail)
        .onAppear {
            if replyBody.isEmpty { generateVerificationDraft(forceLive: false) }
            if isAiLive && !isDemoActive { runLiveAudit(forceRefresh: false) }
        }
        .onDisappear {
            auditTask?.cancel()
            replyTask?.cancel()
            copyResetTask?.cancel()
        }
    }

    // MARK: - Header & Controls

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.24), lineWidth: 1)
                Image(systemName: "shield.lefthalf.filled.badge.checkmark")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 1.5) {
                Text(s("link_ai.sheet.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary).lineLimit(1)
                Text(s("link_ai.sheet.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            HStack(spacing: 4) {
                Image(systemName: "lock.shield.fill").font(.system(size: 10, weight: .semibold))
                Text(s("link_ai.sheet.privacy_badge")).font(.system(size: 10.5, weight: .semibold))
            }
            .foregroundStyle(palette.accentSuccess)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Capsule().fill(palette.accentSuccessSoft))

            Button { dismiss() } label: {
                Text(s("link_ai.sheet.close")).plumeFont(PlumeTypography.caption).fontWeight(.medium)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.surfaceCard)
    }

    private var summaryControlsBar: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 8) {
                verdictBadge(report.overallVerdict)
                sourceBadge
                Text(report.headline).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(palette.inkPrimary).lineLimit(1)
                Spacer(minLength: 4)
                Text(LinkInspectorAiL10n.format(
                    "link_ai.sheet.stats_line", localeCode: localeCode,
                    Int64(report.totalAuditedCount), Int64(report.riskyLinkCount), Int64(report.privacyExposureCount)
                ))
                .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                .foregroundStyle(palette.inkSecondary)
            }

            Text(report.executiveSummary)
                .font(.system(size: 11.5))
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)

            if bilingualMode, let counterpart = report.bilingualCounterpartSummary, !counterpart.isEmpty {
                HStack(alignment: .top, spacing: 6) {
                    Text(report.bilingualCounterpartLanguageCode?.uppercased() ?? "BI")
                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(palette.accentAi)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.accentAiSoft))
                    Text(counterpart).font(.system(size: 11)).foregroundStyle(palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
                }
                .padding(7)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle.opacity(0.65)))
            }

            if let auditError, !auditError.isEmpty {
                Text(LinkInspectorAiL10n.format("link_ai.state.error_prefix", localeCode: localeCode, auditError))
                    .font(.system(size: 10.5)).foregroundStyle(palette.accentWarning).lineLimit(1)
            }

            HStack(spacing: 8) {
                filterToggleButton(all: true)
                if report.riskyLinkCount > 0 { filterToggleButton(all: false) }
                Divider().frame(height: 16)

                Menu {
                    ForEach(TranslationTargetLanguage.allCases) { lang in
                        Button {
                            targetLanguage = lang
                            rebuildBaselineForLanguage()
                            if isAiLive && !isDemoActive { runLiveAudit(forceRefresh: false) }
                        } label: {
                            if lang == targetLanguage { Label(lang.nativeName, systemImage: "checkmark") }
                            else { Text(lang.nativeName) }
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "globe").font(.system(size: 10.5))
                        Text("\(s("link_ai.sheet.target_lang")): \(targetLanguage.nativeName)").font(.system(size: 11, weight: .medium))
                    }
                    .foregroundStyle(palette.inkPrimary)
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                }
                .menuStyle(.borderlessButton)
                .fixedSize()

                Toggle(isOn: $bilingualMode) {
                    Text(s("link_ai.sheet.bilingual_toggle")).font(.system(size: 11, weight: .medium)).foregroundStyle(palette.inkSecondary)
                }
                .toggleStyle(.checkbox)

                Spacer(minLength: 4)

                Button { copyMarkdownReport() } label: {
                    let isCopied = copiedTag == "md_report"
                    Label(s(isCopied ? "link_ai.sheet.copied_report" : "link_ai.sheet.copy_report"), systemImage: isCopied ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 11, weight: .medium))
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))

                Button { runLiveAudit(forceRefresh: true) } label: {
                    HStack(spacing: 4) {
                        if isAuditing { ProgressView().controlSize(.mini) }
                        else { Image(systemName: "sparkles").font(.system(size: 10.5, weight: .semibold)) }
                        Text(s(isAuditing ? "link_ai.sheet.refreshing" : "link_ai.sheet.refresh")).font(.system(size: 11, weight: .semibold))
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .disabled(isAuditing)
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasList.opacity(0.6))
    }

    private var aiDisabledBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "info.circle").font(.system(size: 11.5)).foregroundStyle(palette.accentAi)
            Text(s("link_ai.sheet.ai_disabled_notice")).font(.system(size: 11)).foregroundStyle(palette.inkSecondary)
            Spacer(minLength: 4)
            Button(s("link_ai.sheet.open_ai_settings")) {
                store?.selectedSettingsTab = .ai
                openSettings()
                dismiss()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, 6)
        .background(palette.accentAiSoft.opacity(0.35))
    }

    @ViewBuilder
    private var linksScrollSection: some View {
        if displayedItems.isEmpty {
            VStack(spacing: 8) {
                Image(systemName: "link.badge.plus").font(.system(size: 22)).foregroundStyle(palette.inkTertiary)
                Text(s("link_ai.state.empty_links")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView(.vertical, showsIndicators: true) {
                LazyVStack(alignment: .leading, spacing: 10) {
                    ForEach(displayedItems) { item in
                        LinkAuditItemCardView(
                            item: item,
                            localeCode: localeCode,
                            bilingualMode: bilingualMode,
                            isUnlocked: unlockedRiskyCopyIds.contains(item.linkId),
                            copiedTag: copiedTag,
                            onUnlockRiskyCopy: {
                                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                                    _ = unlockedRiskyCopyIds.insert(item.linkId)
                                }
                            },
                            onCopyValue: { value, tag in copyValue(value, tag: tag) }
                        )
                    }
                }
                .padding(PlumeMetrics.space4)
            }
        }
    }

    // MARK: - Cross-Language Sender Verification Reply Lab

    private var verificationReplyLabSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { replyLabExpanded.toggle() }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "envelope.badge.shield.half.filled").font(.system(size: 12, weight: .semibold)).foregroundStyle(palette.accentPrimary)
                    Text(s("link_ai.reply.header")).font(.system(size: 12, weight: .semibold)).foregroundStyle(palette.inkPrimary)
                    Text(s("link_ai.reply.subtitle")).font(.system(size: 10.5)).foregroundStyle(palette.inkSecondary).lineLimit(1)
                    Spacer(minLength: 4)
                    if let fg = replyFactGuard { factGuardPill(fg) }
                    Image(systemName: replyLabExpanded ? "chevron.down" : "chevron.up").font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.inkTertiary)
                }
                .padding(.horizontal, PlumeMetrics.space4)
                .padding(.vertical, 9)
                .background(palette.surfaceCard)
            }
            .buttonStyle(.plain)

            if replyLabExpanded {
                Divider().overlay(palette.borderSubtle)
                VStack(alignment: .leading, spacing: 8) {
                    replyControlsRow
                    replyEditorAndBackTranslationRow
                    replyFooterActionsRow
                }
                .padding(.horizontal, PlumeMetrics.space4)
                .padding(.vertical, 10)
                .background(palette.canvasList.opacity(0.75))
            }
        }
    }

    private var replyControlsRow: some View {
        HStack(spacing: 8) {
            ForEach(LinkVerificationReplyTone.allCases) { item in
                let isActive = replyTone == item
                Button {
                    replyTone = item
                    generateVerificationDraft(forceLive: isAiLive && !isDemoActive)
                } label: {
                    Text(item.localizedTitle(localeCode: localeCode))
                        .font(.system(size: 10.5, weight: isActive ? .semibold : .medium))
                        .foregroundStyle(isActive ? palette.accentPrimary : palette.inkSecondary)
                        .padding(.horizontal, 8).padding(.vertical, 4)
                        .background(Capsule().fill(isActive ? palette.accentPrimarySoft : palette.surfaceCard))
                        .overlay(Capsule().strokeBorder(isActive ? palette.accentPrimary.opacity(0.32) : palette.borderSubtle, lineWidth: 1))
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
                .focusEffectDisabled()
            }

            Menu {
                Button {
                    recipientLanguageOverride = nil
                    generateVerificationDraft(forceLive: isAiLive && !isDemoActive)
                } label: {
                    let label = LinkInspectorAiL10n.format("link_ai.reply.lang_auto", localeCode: localeCode, autoDetectedSenderLanguage.nativeName)
                    if recipientLanguageOverride == nil { Label(label, systemImage: "checkmark") } else { Text(label) }
                }
                Divider()
                ForEach(TranslationTargetLanguage.allCases) { lang in
                    Button {
                        recipientLanguageOverride = lang
                        generateVerificationDraft(forceLive: isAiLive && !isDemoActive)
                    } label: {
                        if recipientLanguageOverride == lang { Label(lang.nativeName, systemImage: "checkmark") } else { Text(lang.nativeName) }
                    }
                }
            } label: {
                let langTitle = recipientLanguageOverride?.nativeName
                    ?? LinkInspectorAiL10n.format("link_ai.reply.lang_auto", localeCode: localeCode, autoDetectedSenderLanguage.nativeName)
                HStack(spacing: 4) {
                    Image(systemName: "character.bubble").font(.system(size: 10))
                    Text(langTitle).font(.system(size: 10.5, weight: .medium))
                }
                .foregroundStyle(palette.inkPrimary)
                .padding(.horizontal, 8).padding(.vertical, 4)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
            .menuStyle(.borderlessButton)
            .fixedSize()

            Spacer(minLength: 4)

            let glossaryCount = TranslationGlossaryStore.shared.enabledCount
            if glossaryCount > 0 {
                pillChip(LinkInspectorAiL10n.format("link_ai.reply.glossary_badge", localeCode: localeCode, Int64(glossaryCount)), fg: palette.accentAi, bg: palette.accentAiSoft)
            }

            Button { generateVerificationDraft(forceLive: isAiLive && !isDemoActive) } label: {
                HStack(spacing: 4) {
                    if isGeneratingReply { ProgressView().controlSize(.mini) } else { Image(systemName: "wand.and.stars").font(.system(size: 10)) }
                    Text(s(isGeneratingReply ? "link_ai.reply.generating" : "link_ai.reply.regenerate")).font(.system(size: 10.5, weight: .semibold))
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(isGeneratingReply)
        }
    }

    private var replyEditorAndBackTranslationRow: some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                TextField(s("link_ai.reply.subject_label"), text: $replySubject)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 11, weight: .medium))
                TextEditor(text: $replyBody)
                    .font(.system(size: 11))
                    .scrollContentBackground(.hidden)
                    .padding(6)
                    .frame(height: 92)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                    .onChange(of: replyBody) { _, newValue in refreshFactGuard(forSubject: replySubject, body: newValue) }
            }
            .frame(maxWidth: .infinity)

            VStack(alignment: .leading, spacing: 4) {
                Text(LinkInspectorAiL10n.format("link_ai.reply.back_translation_label", localeCode: localeCode, nativeLanguage.nativeName))
                    .font(.system(size: 10.5, weight: .semibold)).foregroundStyle(palette.inkTertiary)
                ScrollView(.vertical, showsIndicators: true) {
                    Text(replyBackTranslation.isEmpty ? "—" : replyBackTranslation)
                        .font(.system(size: 11)).foregroundStyle(palette.inkSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled)
                }
                .padding(7)
                .frame(height: 118)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
            .frame(width: 245)
        }
    }

    private var replyFooterActionsRow: some View {
        HStack(spacing: 8) {
            if let fg = replyFactGuard, !fg.unredactedUrlsFound.isEmpty {
                Text(s("link_ai.fact_guard.unredacted_url")).font(.system(size: 10)).foregroundStyle(palette.accentSuccess)
            }
            Spacer(minLength: 4)
            Button {
                let (safeSubj, _) = LinkInspectorAiEngine.redactRawUrls(in: replySubject)
                let (safeBody, _) = LinkInspectorAiEngine.redactRawUrls(in: replyBody)
                copyValue("\(safeSubj)\n\n\(safeBody)", tag: "reply_copy")
            } label: {
                let isCopied = copiedTag == "reply_copy"
                Label(s(isCopied ? "link_ai.reply.copied" : "link_ai.reply.copy"), systemImage: isCopied ? "checkmark" : "doc.on.doc")
                    .font(.system(size: 11, weight: .medium))
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(replyBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

            Button { openVerificationInCompose() } label: {
                Label(s("link_ai.reply.open_compose"), systemImage: "paperplane.fill").font(.system(size: 11, weight: .semibold))
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .disabled(replyBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }

    // MARK: - Small UI Helpers

    private var sourceBadge: some View {
        let (key, fg, bg): (String, Color, Color) = if report.isDemoFallback {
            ("link_ai.badge.demo", palette.accentAi, palette.accentAiSoft)
        } else if report.isFromCache {
            ("link_ai.badge.cached", palette.accentPrimary, palette.accentPrimarySoft)
        } else if report.isHeuristicFallback {
            ("link_ai.badge.heuristic", palette.inkSecondary, palette.surfaceSubtle)
        } else {
            ("link_ai.badge.live", palette.accentSuccess, palette.accentSuccessSoft)
        }
        return pillChip(s(key), fg: fg, bg: bg)
    }

    private func filterToggleButton(all: Bool) -> some View {
        let active = flaggedOnly == !all
        let title = all
            ? LinkInspectorAiL10n.format("link_ai.sheet.filter_all", localeCode: localeCode, Int64(report.totalAuditedCount))
            : LinkInspectorAiL10n.format("link_ai.sheet.filter_flagged", localeCode: localeCode, Int64(report.riskyLinkCount))
        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { flaggedOnly = !all }
        } label: {
            Text(title)
                .font(.system(size: 10.5, weight: active ? .semibold : .medium))
                .foregroundStyle(active ? palette.accentPrimary : palette.inkSecondary)
                .padding(.horizontal, 8).padding(.vertical, 4)
                .background(Capsule().fill(active ? palette.accentPrimarySoft : palette.surfaceCard))
                .overlay(Capsule().strokeBorder(active ? palette.accentPrimary.opacity(0.32) : palette.borderSubtle, lineWidth: 1))
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
        .focusEffectDisabled()
    }

    private func verdictBadge(_ verdict: LinkClearanceVerdict) -> some View {
        HStack(spacing: 4) {
            Image(systemName: verdict.systemImage).font(.system(size: 10, weight: .semibold))
            Text(verdict.localizedTitle(localeCode: localeCode)).font(.system(size: 10.5, weight: .semibold))
        }
        .foregroundStyle(verdictColor(verdict))
        .padding(.horizontal, 7).padding(.vertical, 3)
        .background(Capsule().fill(verdictSoftColor(verdict)))
    }

    private func factGuardPill(_ fg: LinkFactGuardReport) -> some View {
        let label = fg.passed
            ? s("link_ai.fact_guard.passed")
            : LinkInspectorAiL10n.format("link_ai.fact_guard.warning", localeCode: localeCode, Int64(fg.currencyShifts.count + fg.missingTokens.count))
        return pillChip(label, fg: fg.passed ? palette.accentSuccess : palette.accentWarning, bg: fg.passed ? palette.accentSuccessSoft : palette.accentWarningSoft)
    }

    private func pillChip(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text).font(.system(size: 10, weight: .semibold)).foregroundStyle(fg)
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(bg))
            .fixedSize(horizontal: true, vertical: false)
    }

    private func verdictColor(_ v: LinkClearanceVerdict) -> Color {
        switch v { case .safe: palette.accentSuccess; case .verifyFirst: palette.accentWarning; case .suspicious, .doNotClick: palette.accentDanger }
    }
    private func verdictSoftColor(_ v: LinkClearanceVerdict) -> Color {
        switch v { case .safe: palette.accentSuccessSoft; case .verifyFirst: palette.accentWarningSoft; case .suspicious, .doNotClick: palette.accentDangerSoft }
    }

    // MARK: - Actions & Live AI Orchestration

    private func rebuildBaselineForLanguage() {
        report = LinkInspectorAiEngine.buildLocalBaselineReport(
            summary: summary, subject: subject, senderAddress: senderAddress,
            bodyExcerpt: bodyExcerpt, localeCode: localeCode, targetLanguage: targetLanguage, isDemo: isDemoActive
        )
    }

    private func runLiveAudit(forceRefresh: Bool) {
        auditTask?.cancel()
        auditError = nil
        let chosenLang = targetLanguage
        let baseline = LinkInspectorAiEngine.buildLocalBaselineReport(
            summary: summary, subject: subject, senderAddress: senderAddress,
            bodyExcerpt: bodyExcerpt, localeCode: localeCode, targetLanguage: chosenLang, isDemo: isDemoActive
        )
        guard isAiLive, !isDemoActive, let store else { report = baseline; return }

        let corpus = "\(subject)\n\(senderAddress)\n\(bodyExcerpt)\n\(summary.links.map(\.targetHost).joined(separator: " "))"
        let glossary = LinkInspectorAiEngine.activeGlossaryEntries(matching: corpus, isDemo: isDemoActive, localeCode: localeCode)
        let cacheKey = LinkInspectorAiEngine.cacheKey(
            summary: summary, subject: subject, senderAddress: senderAddress,
            targetLanguage: chosenLang, glossaryFingerprint: glossary.fingerprint
        )
        let signals = LinkInspectorAiEngine.extractLocalForensicSignals(
            summary: summary, subject: subject, senderAddress: senderAddress,
            bodyExcerpt: bodyExcerpt, localeCode: chosenLang.rawValue
        )

        isAuditing = true
        auditTask = Task { @MainActor in
            defer { isAuditing = false }
            if !forceRefresh,
               let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
               let cached = LinkInspectorAiEngine.decodeCache(cachedJson), !Task.isCancelled {
                report = cached
                return
            }

            let prompt = LinkInspectorAiEngine.buildAuditPrompt(
                signals: signals, subject: subject, senderAddress: senderAddress, bodyExcerpt: bodyExcerpt,
                targetLanguage: chosenLang, uiLocaleCode: localeCode, glossaryTerms: glossary.entries
            )
            let anchorId = messageId.isEmpty ? (store.selectedDetail?.summary.id ?? store.messages.first?.id ?? "") : messageId

            do {
                let rawResponse: String
                if !anchorId.isEmpty {
                    rawResponse = try await store.client.aiDraftReply(messageId: anchorId, instruction: prompt, outputLanguage: chosenLang.aiLanguageCode).body
                } else {
                    rawResponse = try await store.client.aiCompleteText(
                        system: "Link Security Audit",
                        prompt: prompt,
                        scenario: "analysis",
                        outputLanguage: chosenLang.aiLanguageCode,
                        responseFormat: "json",
                        glossary: TranslationGlossaryStore.shared.rpcGlossaryParams
                    ).text
                }
                guard !Task.isCancelled else { return }
                let parsed = LinkInspectorAiEngine.parseAuditResponse(rawResponse, fallback: baseline, targetLanguage: chosenLang)
                report = parsed
                if let encoded = LinkInspectorAiEngine.encodeCache(LinkInspectorAiCacheEnvelope(report: parsed)) {
                    try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
                }
            } catch {
                guard !Task.isCancelled else { return }
                auditError = error.localizedDescription
                report = baseline
            }
        }
    }

    private func generateVerificationDraft(forceLive: Bool) {
        replyTask?.cancel()
        let chosenLang = effectiveRecipientLanguage
        let chosenTone = replyTone
        let glossary = LinkInspectorAiEngine.activeGlossaryEntries(matching: "\(subject)\n\(bodyExcerpt)", isDemo: isDemoActive, localeCode: localeCode)

        if !forceLive || !isAiLive || isDemoActive || store == nil {
            applyDraft(LinkInspectorAiEngine.demoVerificationReply(
                report: report, subject: subject, senderAddress: senderAddress, tone: chosenTone,
                recipientLanguage: chosenLang, uiLocaleCode: localeCode, glossaryEntries: glossary.entries, isDemoFallback: isDemoActive
            ))
            return
        }

        guard let store else { return }
        let prompt = LinkInspectorAiEngine.buildVerificationReplyPrompt(
            report: report, subject: subject, senderAddress: senderAddress, bodyExcerpt: bodyExcerpt,
            tone: chosenTone, recipientLanguage: chosenLang, uiLocaleCode: localeCode, glossaryTerms: glossary.entries
        )
        let anchorId = messageId.isEmpty ? (store.selectedDetail?.summary.id ?? store.messages.first?.id ?? "") : messageId

        isGeneratingReply = true
        replyTask = Task { @MainActor in
            defer { isGeneratingReply = false }
            do {
                let rawBody: String
                let rawSubj: String?
                if !anchorId.isEmpty {
                    let res = try await store.client.aiDraftReply(messageId: anchorId, instruction: prompt, outputLanguage: chosenLang.aiLanguageCode)
                    rawBody = res.body; rawSubj = res.subject
                } else {
                    let res = try await store.client.aiCompleteText(
                        system: "Link Verification Reply Draft",
                        prompt: prompt,
                        scenario: "compose",
                        outputLanguage: chosenLang.aiLanguageCode,
                        responseFormat: "json",
                        glossary: TranslationGlossaryStore.shared.rpcGlossaryParams
                    )
                    rawBody = res.text; rawSubj = nil
                }
                guard !Task.isCancelled else { return }
                var parsed = LinkInspectorAiEngine.parseVerificationReplyResponse(
                    rawBody, rawSubject: rawSubj, report: report, subject: subject, senderAddress: senderAddress,
                    bodyExcerpt: bodyExcerpt, tone: chosenTone, recipientLanguage: chosenLang,
                    uiLocaleCode: localeCode, glossaryEntries: glossary.entries
                )
                if parsed.backTranslation.isEmpty && chosenLang != nativeLanguage,
                   let back = try? await store.client.aiTranslateText(
                       subject: parsed.subject, body: parsed.body, targetLanguage: nativeLanguage.aiLanguageCode,
                       glossary: TranslationGlossaryStore.shared.rpcGlossaryParams
                   ), !Task.isCancelled {
                    parsed.backTranslation = LinkInspectorAiEngine.redactRawUrls(in: back.translatedBody).sanitized.trimmingCharacters(in: .whitespacesAndNewlines)
                }
                guard !Task.isCancelled else { return }
                applyDraft(parsed)
            } catch {
                guard !Task.isCancelled else { return }
                applyDraft(LinkInspectorAiEngine.demoVerificationReply(
                    report: report, subject: subject, senderAddress: senderAddress, tone: chosenTone,
                    recipientLanguage: chosenLang, uiLocaleCode: localeCode, glossaryEntries: glossary.entries, isDemoFallback: false
                ))
            }
        }
    }

    private func applyDraft(_ draft: LinkVerificationDraftResult) {
        replySubject = draft.subject
        replyBody = draft.body
        replyBackTranslation = draft.backTranslation
        replyFactGuard = draft.factGuard
    }

    private func refreshFactGuard(forSubject subj: String, body: String) {
        let glossary = LinkInspectorAiEngine.activeGlossaryEntries(matching: "\(subject)\n\(bodyExcerpt)", isDemo: isDemoActive, localeCode: localeCode)
        replyFactGuard = LinkInspectorAiEngine.verifyFactGuard(
            sourceContext: "\(subject)\n\(bodyExcerpt)\n\(report.items.map(\.targetHost).joined(separator: " "))",
            generatedReply: "\(subj)\n\(body)",
            glossary: glossary.entries
        )
    }

    private func copyMarkdownReport() {
        let md = LinkInspectorAiEngine.exportMarkdownReport(
            report: report, subject: subject, senderAddress: senderAddress, localeCode: localeCode, includeBilingual: bilingualMode
        )
        copyValue(md, tag: "md_report")
    }

    private func copyValue(_ value: String, tag: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(value, forType: .string)
        copyResetTask?.cancel()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { copiedTag = tag }
        copyResetTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(1600))
            guard !Task.isCancelled else { return }
            PlumeMotion.perform(PlumeMotion.hover, reduceMotion: reduceMotion) { if copiedTag == tag { copiedTag = nil } }
        }
    }

    private func openVerificationInCompose() {
        let (safeSubj, _) = LinkInspectorAiEngine.redactRawUrls(in: replySubject)
        let (safeBody, _) = LinkInspectorAiEngine.redactRawUrls(in: replyBody)
        if let onOpenVerificationCompose {
            dismiss()
            onOpenVerificationCompose(safeSubj, safeBody)
            return
        }
        guard let store else { return }
        if let detail = store.selectedDetail {
            store.prepareReply(detail: detail, replyAll: false)
            let sig = store.signatureForAccount(id: detail.summary.accountId, context: .reply)
            store.composeState.subject = safeSubj
            store.composeState.body = ComposeSignatureHelper.applyInitialSignature(body: safeBody, signature: sig)
        } else {
            store.prepareNewCompose()
            let acctId = store.composeState.accountId.isEmpty ? (store.accounts.first?.id ?? "") : store.composeState.accountId
            store.composeState.accountId = acctId
            store.composeState.to = senderAddress
            store.composeState.subject = safeSubj
            let sig = store.signatureForAccount(id: acctId, context: .newMessage)
            store.composeState.body = ComposeSignatureHelper.applyInitialSignature(body: safeBody, signature: sig)
        }
        store.composeState.suggestedTranslateLanguage = effectiveRecipientLanguage
        openWindow(id: "compose")
        dismiss()
    }
}
