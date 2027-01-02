import PlumeAppCore
import PlumeModels
import PlumeProductivityKit
import SwiftUI

/// 780x580 Plume Atelier modal studio for deep bilingual action task mining,
/// owner/priority triage, Reminders-ready batch adoption, and 7-language ETA confirmation
/// or colleague delegation drafting with back-translation and Fact Guard verification.
package struct EmailActionTasksAiStudioSheetView: View {
    package let messageSubject: String
    package let senderName: String
    package let analysis: EmailTaskAiAnalysis?
    package let replyDraft: EmailTaskAiReplyDraft?
    package let isAnalyzing: Bool
    package let isGeneratingReply: Bool
    package let errorMessage: String?
    package let statusMessage: String?
    package let isAiEnabled: Bool
    package let isDemoActive: Bool
    package let localeCode: String
    @Binding package var titleFormat: EmailTaskAiTitleFormat
    package let onRefreshAnalysis: () -> Void
    package let onAdoptItem: (EmailTaskAiExtractedItem) -> Void
    package let onAdoptAllNew: () -> Void
    package let onCopyBilingualMarkdown: () -> Void
    package let onGenerateReply: (EmailTaskAiReplyMode, EmailTaskAiLanguage, EmailTaskAiTone, String, String, Bool) -> Void
    package let onCopyReplyDraft: (EmailTaskAiReplyDraft) -> Void
    package let onOpenReplyInCompose: (EmailTaskAiReplyDraft) -> Void
    package let onOpenAiSettings: () -> Void
    package let onClose: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var activeTab: EmailTaskAiStudioTab = .mining
    @State private var ownerFilter: EmailTaskAiOwnerFilter = .all
    @State private var replyMode: EmailTaskAiReplyMode = .confirmEta
    @State private var replyLanguage: EmailTaskAiLanguage = .en
    @State private var replyTone: EmailTaskAiTone = .polite
    @State private var delegateName: String = ""
    @State private var customNote: String = ""
    @State private var didSeedReplyLanguage: Bool = false

    package init(
        messageSubject: String, senderName: String, analysis: EmailTaskAiAnalysis?, replyDraft: EmailTaskAiReplyDraft?,
        isAnalyzing: Bool, isGeneratingReply: Bool, errorMessage: String?, statusMessage: String?,
        isAiEnabled: Bool, isDemoActive: Bool, localeCode: String, titleFormat: Binding<EmailTaskAiTitleFormat>,
        onRefreshAnalysis: @escaping () -> Void, onAdoptItem: @escaping (EmailTaskAiExtractedItem) -> Void,
        onAdoptAllNew: @escaping () -> Void, onCopyBilingualMarkdown: @escaping () -> Void,
        onGenerateReply: @escaping (EmailTaskAiReplyMode, EmailTaskAiLanguage, EmailTaskAiTone, String, String, Bool) -> Void,
        onCopyReplyDraft: @escaping (EmailTaskAiReplyDraft) -> Void, onOpenReplyInCompose: @escaping (EmailTaskAiReplyDraft) -> Void,
        onOpenAiSettings: @escaping () -> Void, onClose: @escaping () -> Void
    ) {
        self.messageSubject = messageSubject; self.senderName = senderName; self.analysis = analysis
        self.replyDraft = replyDraft; self.isAnalyzing = isAnalyzing; self.isGeneratingReply = isGeneratingReply
        self.errorMessage = errorMessage; self.statusMessage = statusMessage; self.isAiEnabled = isAiEnabled
        self.isDemoActive = isDemoActive; self.localeCode = localeCode; self._titleFormat = titleFormat
        self.onRefreshAnalysis = onRefreshAnalysis; self.onAdoptItem = onAdoptItem; self.onAdoptAllNew = onAdoptAllNew
        self.onCopyBilingualMarkdown = onCopyBilingualMarkdown; self.onGenerateReply = onGenerateReply
        self.onCopyReplyDraft = onCopyReplyDraft; self.onOpenReplyInCompose = onOpenReplyInCompose
        self.onOpenAiSettings = onOpenAiSettings; self.onClose = onClose
    }

    private func s(_ key: String) -> String { EmailActionTasksAiL10n.string(key, localeCode: localeCode) }

    private func sf(_ key: String, _ args: CVarArg...) -> String {
        let locale = Locale(identifier: localeCode.lowercased().hasPrefix("zh") ? "zh_Hans" : "en")
        return String(format: s(key), locale: locale, arguments: args)
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)
            tabNavigationBar
            Divider().overlay(palette.borderSubtle)

            if let errorMessage, !errorMessage.isEmpty {
                stripBanner(errorMessage, icon: "exclamationmark.triangle.fill", tint: palette.accentWarning, softBg: palette.accentWarningSoft)
            }
            if let statusMessage, !statusMessage.isEmpty {
                stripBanner(statusMessage, icon: "checkmark.circle.fill", tint: palette.accentSuccess, softBg: palette.accentSuccessSoft)
            }

            Group {
                switch activeTab {
                case .mining: miningWorkspace
                case .reply: replyWorkspace
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            Divider().overlay(palette.borderSubtle)
            footerBar
        }
        .frame(width: 780, height: 580)
        .background(palette.canvasDetail)
        .task { syncInitialReplyLanguageIfNeeded() }
        .onChange(of: analysis?.detectedSourceLanguage) { _, newLang in
            if let newLang, !didSeedReplyLanguage { replyLanguage = newLang; didSeedReplyLanguage = true }
        }
        .onChange(of: activeTab) { _, tab in
            if tab == .reply && replyDraft == nil && !isGeneratingReply { triggerReplyGeneration(forceRefresh: false) }
        }
        .onChange(of: replyMode) { _, _ in if activeTab == .reply { triggerReplyGeneration(forceRefresh: false) } }
        .onChange(of: replyLanguage) { _, _ in if activeTab == .reply { triggerReplyGeneration(forceRefresh: false) } }
        .onChange(of: replyTone) { _, _ in if activeTab == .reply { triggerReplyGeneration(forceRefresh: false) } }
    }

    // MARK: - Header & Tab Bar

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "sparkles").font(.system(size: 14, weight: .semibold)).foregroundStyle(palette.accentAi)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 1.5) {
                HStack(spacing: 6) {
                    Text(s("action_tasks_ai.studio.title"))
                        .plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary).lineLimit(1)
                    if let analysis {
                        pill(sf("action_tasks_ai.studio.source_lang", analysis.detectedSourceLanguage.nativeName), fg: palette.accentAi, bg: palette.accentAiSoft)
                        factGuardPill(analysis.factCheck)
                    }
                }
                Text(messageSubject.isEmpty ? s("action_tasks_ai.studio.subtitle") : messageSubject)
                    .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            if !isAiEnabled && !isDemoActive {
                Button(s("action_tasks_ai.drawer.open_settings"), action: onOpenAiSettings)
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }
            Button(s("action_tasks_ai.studio.close"), action: onClose)
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
    }

    private var tabNavigationBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            ForEach(EmailTaskAiStudioTab.allCases) { tab in
                chipButton(
                    title: tab.localizedTitle(localeCode: localeCode), systemImage: tab.systemImage,
                    isSelected: activeTab == tab, accent: palette.accentAi, softBg: palette.accentAiSoft, showBorder: true
                ) {
                    activeTab = tab
                }
            }
            Spacer(minLength: PlumeMetrics.space2)
            if activeTab == .mining {
                PlumeIconButton(
                    systemImage: "arrow.clockwise", isDisabled: isAnalyzing, size: 24, iconSize: 11,
                    helpText: s("action_tasks_ai.drawer.refresh"), accessibilityLabelText: s("action_tasks_ai.drawer.refresh"),
                    action: onRefreshAnalysis
                )
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2)
        .background(palette.surfaceSubtle.opacity(0.45))
    }

    // MARK: - Tab 1: Deep Mining & Bilingual Adopt

    private var miningWorkspace: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            if isAnalyzing && analysis == nil {
                VStack(spacing: PlumeMetrics.space2) {
                    ProgressView()
                    Text(s("action_tasks_ai.drawer.loading")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let analysis {
                summaryAndFactCard(analysis)
                ownerFilterAndFormatBar(analysis)
                let filteredItems = analysis.items.filter { ownerFilter.matches($0.owner) }
                if filteredItems.isEmpty {
                    Text(s("action_tasks_ai.mining.empty_filter"))
                        .plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                            ForEach(filteredItems) { studioItemCard($0) }
                        }
                        .padding(.bottom, PlumeMetrics.space2)
                    }
                }
            } else {
                Text(s("action_tasks_ai.drawer.empty"))
                    .plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .padding(PlumeMetrics.space4)
    }

    private func summaryAndFactCard(_ analysis: EmailTaskAiAnalysis) -> some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd, padding: EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12),
            elevation: .flat, accentBarColor: palette.accentAi, tint: palette.accentAi
        ) {
            VStack(alignment: .leading, spacing: 5) {
                Text(analysis.summaryHeadline).plumeFont(PlumeTypography.callout).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                Text(analysis.summaryNarrative).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                if !analysis.factCheck.sourceFacts.isEmpty {
                    HStack(spacing: 6) {
                        Image(systemName: analysis.factCheck.isClean ? "checkmark.shield.fill" : "exclamationmark.shield.fill")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(analysis.factCheck.isClean ? palette.accentSuccess : palette.accentWarning)
                        let factLine = analysis.factCheck.isClean
                            ? sf("action_tasks_ai.mining.fact_preserved", Int64(analysis.factCheck.preservedFacts.count), analysis.factCheck.preservedFacts.prefix(5).joined(separator: ", "))
                            : sf("action_tasks_ai.mining.fact_missing", analysis.factCheck.missingFacts.joined(separator: ", "))
                        Text(factLine).plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(analysis.factCheck.isClean ? palette.accentSuccess : palette.accentWarning).lineLimit(2)
                    }
                    .padding(.top, 2)
                }
            }
        }
    }

    private func ownerFilterAndFormatBar(_ analysis: EmailTaskAiAnalysis) -> some View {
        HStack(spacing: PlumeMetrics.space2) {
            ForEach(EmailTaskAiOwnerFilter.allCases) { filter in
                let count = analysis.items.filter { filter.matches($0.owner) }.count
                chipButton(
                    title: "\(filter.localizedTitle(localeCode: localeCode)) \(count)",
                    isSelected: ownerFilter == filter, accent: palette.accentPrimary, softBg: palette.accentPrimarySoft
                ) { ownerFilter = filter }
            }
            Spacer(minLength: PlumeMetrics.space2)
            HStack(spacing: 4) {
                Text(s("action_tasks_ai.format.label")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                ForEach(EmailTaskAiTitleFormat.allCases) { fmt in
                    chipButton(
                        title: fmt.localizedTitle(localeCode: localeCode),
                        isSelected: titleFormat == fmt, accent: palette.accentAi, softBg: palette.accentAiSoft
                    ) { titleFormat = fmt }
                }
            }
        }
    }

    private func studioItemCard(_ item: EmailTaskAiExtractedItem) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        let pTint = priorityColor(item.priority); let oTint = ownerColor(item.owner)
        let adoptTitle = EmailActionTasksAiEngine.formatTitle(for: item, format: titleFormat)
        return VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                iconPill(item.priority.localizedTitle(localeCode: localeCode), systemImage: item.priority.systemImage, fg: pTint, bg: pTint.opacity(palette.isDark ? 0.20 : 0.12))
                iconPill(item.owner.localizedTitle(localeCode: localeCode), systemImage: item.owner.systemImage, fg: oTint, bg: oTint.opacity(palette.isDark ? 0.18 : 0.10))
                if let due = item.dueHint, !due.isEmpty { iconPill(due, systemImage: "clock", fg: palette.accentWarning, bg: palette.accentWarningSoft) }
                if let tz = item.timezoneCue, !tz.isEmpty { pill(tz, fg: palette.inkSecondary, bg: palette.surfaceSubtle) }
                Spacer(minLength: 0)
                PlumeSubtlePillButton(title: s("action_tasks_ai.mining.draft_reply_for_item"), systemImage: "arrowshape.turn.up.left", horizontalPadding: 8) {
                    jumpToReplyForItem(item)
                }
                if item.isAlreadyInChecklist {
                    iconPill(s("action_tasks_ai.drawer.in_checklist"), systemImage: "checkmark.circle.fill", fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
                } else {
                    PlumeSubtlePillButton(title: s("action_tasks_ai.drawer.adopt_one"), systemImage: "plus", prominentTint: palette.accentPrimary, horizontalPadding: 9) {
                        onAdoptItem(item)
                    }
                }
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Text(s("action_tasks_ai.mining.reminders_label") + ":")
                        .font(.system(size: 10.5, weight: .semibold)).foregroundStyle(palette.inkTertiary)
                    Text(adoptTitle).plumeFont(PlumeTypography.callout).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if item.sourceTitle != item.translatedTitle {
                    Text(item.sourceTitle).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            HStack(alignment: .top, spacing: 6) {
                Text(s("action_tasks_ai.mining.evidence_label"))
                    .font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.inkTertiary).padding(.top, 1)
                Text("“\(item.evidenceSnippet)”").plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 8).padding(.vertical, 5).frame(maxWidth: .infinity, alignment: .leading)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))

            if let blocker = item.blockerNote, !blocker.isEmpty {
                HStack(spacing: 5) {
                    Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 10, weight: .semibold))
                    Text("\(s("action_tasks_ai.mining.blocker_label")): \(blocker)").plumeFont(PlumeTypography.timestamp)
                }
                .foregroundStyle(palette.accentWarning)
            }
        }
        .padding(11).background(shape.fill(palette.surfaceCard)).overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Tab 2: Cross-Language Confirm & Delegate Reply

    private var replyWorkspace: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            replyControlsBar
            replyInputsBar
            if isGeneratingReply && replyDraft == nil {
                VStack(spacing: PlumeMetrics.space2) {
                    ProgressView()
                    Text(s("action_tasks_ai.reply.generating")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let draft = replyDraft {
                HStack(alignment: .top, spacing: PlumeMetrics.space3) {
                    targetReplyCard(draft)
                    backTranslationCard(draft)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                Spacer()
            }
        }
        .padding(PlumeMetrics.space4)
    }

    private var replyControlsBar: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: PlumeMetrics.space2) {
                ForEach(EmailTaskAiReplyMode.allCases) { mode in
                    chipButton(
                        title: mode.localizedTitle(localeCode: localeCode), systemImage: mode.systemImage,
                        isSelected: replyMode == mode, accent: palette.accentPrimary, softBg: palette.accentPrimarySoft, showBorder: true
                    ) { replyMode = mode }
                }
                Spacer(minLength: PlumeMetrics.space2)
                Menu {
                    ForEach(EmailTaskAiLanguage.allCases) { lang in
                        Button { replyLanguage = lang } label: {
                            if replyLanguage == lang { Label(lang.nativeName, systemImage: "checkmark") }
                            else { Text(lang.nativeName) }
                        }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "globe").font(.system(size: 10.5, weight: .semibold))
                        Text("\(s("action_tasks_ai.reply.language_label")): \(replyLanguage.nativeName)")
                            .plumeFont(PlumeTypography.timestamp).fontWeight(.semibold)
                    }
                    .foregroundStyle(palette.inkPrimary).padding(.horizontal, 9).padding(.vertical, 4.5)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                }
                .menuStyle(.borderlessButton).fixedSize(horizontal: true, vertical: false)
            }

            HStack(spacing: 6) {
                Text(s("action_tasks_ai.reply.tone_label")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                ForEach(EmailTaskAiTone.allCases) { tone in
                    chipButton(
                        title: tone.localizedTitle(localeCode: localeCode), systemImage: tone.systemImage,
                        isSelected: replyTone == tone, accent: palette.accentAi, softBg: palette.accentAiSoft
                    ) { replyTone = tone }
                }
                Spacer(minLength: 0)
                PlumeSubtlePillButton(
                    title: s("action_tasks_ai.reply.regenerate"), systemImage: "arrow.clockwise",
                    horizontalPadding: 8, isLoading: isGeneratingReply
                ) { triggerReplyGeneration(forceRefresh: true) }
            }
        }
    }

    private var replyInputsBar: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return HStack(spacing: PlumeMetrics.space2) {
            if replyMode == .delegateHandoff {
                HStack(spacing: 6) {
                    Text(s("action_tasks_ai.reply.delegate_label")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                    TextField(s("action_tasks_ai.reply.delegate_placeholder"), text: $delegateName)
                        .textFieldStyle(.plain).plumeFont(PlumeTypography.caption)
                        .onSubmit { triggerReplyGeneration(forceRefresh: true) }
                }
                .padding(.horizontal, 8).padding(.vertical, 5)
                .background(shape.fill(palette.surfaceSubtle)).overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
                .frame(maxWidth: 260)
            }
            HStack(spacing: 6) {
                Text(s("action_tasks_ai.reply.note_label")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                TextField(s("action_tasks_ai.reply.note_placeholder"), text: $customNote)
                    .textFieldStyle(.plain).plumeFont(PlumeTypography.caption)
                    .onSubmit { triggerReplyGeneration(forceRefresh: true) }
            }
            .padding(.horizontal, 8).padding(.vertical, 5)
            .background(shape.fill(palette.surfaceSubtle)).overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
    }

    private func targetReplyCard(_ draft: EmailTaskAiReplyDraft) -> some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd, padding: EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12),
            elevation: .flat, accentBarColor: palette.accentPrimary
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                HStack(spacing: 6) {
                    Text(sf("action_tasks_ai.reply.target_card_title", draft.language.nativeName))
                        .plumeFont(PlumeTypography.callout).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                    Spacer(minLength: 0)
                    if draft.glossaryAppliedCount > 0 {
                        pill(sf("action_tasks_ai.reply.glossary_applied", Int64(draft.glossaryAppliedCount)), fg: palette.accentAi, bg: palette.accentAiSoft)
                    }
                }
                Text("\(s("action_tasks_ai.reply.subject_prefix")) \(draft.subject)")
                    .plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary).textSelection(.enabled)
                Divider().overlay(palette.borderSubtle)
                ScrollView {
                    Text(draft.body).plumeFont(PlumeTypography.body).foregroundStyle(palette.inkPrimary)
                        .frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func backTranslationCard(_ draft: EmailTaskAiReplyDraft) -> some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd, padding: EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12),
            elevation: .flat, accentBarColor: palette.accentAi, tint: palette.accentAi
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                HStack(spacing: 6) {
                    Text(s("action_tasks_ai.reply.back_translation_title"))
                        .plumeFont(PlumeTypography.callout).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                    Spacer(minLength: 0)
                    factGuardPill(draft.factCheck)
                }
                ScrollView {
                    Text(draft.backTranslationBody).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled)
                }
                if !draft.factCheck.sourceFacts.isEmpty {
                    Divider().overlay(palette.borderSubtle)
                    Text(draft.factCheck.isClean ? s("action_tasks_ai.fact.all_clean") : draft.factCheck.warnings.joined(separator: " · "))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(draft.factCheck.isClean ? palette.accentSuccess : palette.accentWarning)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Footer Bar & Reusable Helpers

    private var footerBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            if activeTab == .mining {
                PlumeSubtlePillButton(
                    title: s("action_tasks_ai.mining.copy_markdown"), systemImage: "doc.on.doc",
                    horizontalPadding: 10, isDisabled: analysis == nil, action: onCopyBilingualMarkdown
                )
                Spacer(minLength: 0)
                let newCount = analysis?.newItemsCount ?? 0
                Button(action: onAdoptAllNew) {
                    Label(newCount > 0 ? sf("action_tasks_ai.drawer.adopt_all", Int64(newCount)) : s("action_tasks_ai.drawer.adopt_all_done"), systemImage: "checklist.checked")
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .disabled(newCount == 0)
            } else {
                PlumeSubtlePillButton(
                    title: s("action_tasks_ai.reply.copy_draft"), systemImage: "doc.on.doc",
                    horizontalPadding: 10, isDisabled: replyDraft == nil
                ) { if let replyDraft { onCopyReplyDraft(replyDraft) } }
                Spacer(minLength: 0)
                Button {
                    if let replyDraft { onOpenReplyInCompose(replyDraft) }
                } label: {
                    Label(s("action_tasks_ai.reply.open_compose"), systemImage: "paperplane.fill")
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .disabled(replyDraft == nil)
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
    }

    private func syncInitialReplyLanguageIfNeeded() {
        guard !didSeedReplyLanguage else { return }
        if let detected = analysis?.detectedSourceLanguage { replyLanguage = detected; didSeedReplyLanguage = true }
        else { replyLanguage = EmailTaskAiLanguage.from(code: localeCode) }
    }

    private func triggerReplyGeneration(forceRefresh: Bool) {
        onGenerateReply(replyMode, replyLanguage, replyTone, delegateName, customNote, forceRefresh)
    }

    private func jumpToReplyForItem(_ item: EmailTaskAiExtractedItem) {
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            replyMode = item.owner == .colleague ? .delegateHandoff : .confirmEta
            customNote = item.dueHint.map { "\(item.translatedTitle) (\($0))" } ?? item.translatedTitle
            activeTab = .reply
        }
        triggerReplyGeneration(forceRefresh: true)
    }

    private func chipButton(
        title: String, systemImage: String? = nil, isSelected: Bool, accent: Color, softBg: Color,
        showBorder: Bool = false, action: @escaping () -> Void
    ) -> some View {
        Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion, action)
        } label: {
            HStack(spacing: 4.5) {
                if let systemImage { Image(systemName: systemImage).font(.system(size: 10.5, weight: .semibold)) }
                Text(title).plumeFont(PlumeTypography.timestamp).fontWeight(isSelected ? .semibold : .medium)
            }
            .foregroundStyle(isSelected ? palette.inkPrimary : palette.inkSecondary)
            .padding(.horizontal, 9).padding(.vertical, 4.5)
            .background(Capsule().fill(isSelected ? softBg : palette.surfaceSubtle))
            .overlay(Capsule().strokeBorder(showBorder ? (isSelected ? accent.opacity(0.42) : palette.borderSubtle) : .clear, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private func stripBanner(_ text: String, icon: String, tint: Color, softBg: Color) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 11, weight: .semibold)).foregroundStyle(tint)
            Text(text).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkPrimary).lineLimit(2)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, 5).background(softBg)
    }

    private func factGuardPill(_ factCheck: EmailTaskAiFactCheck) -> some View {
        factCheck.isClean
            ? iconPill(s("action_tasks_ai.badge.fact_ok"), systemImage: "checkmark.shield", fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
            : iconPill(sf("action_tasks_ai.badge.fact_warn", Int64(factCheck.missingFacts.count)), systemImage: "exclamationmark.shield", fg: palette.accentWarning, bg: palette.accentWarningSoft)
    }

    private func pill(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text).font(.system(size: 10, weight: .semibold)).foregroundStyle(fg)
            .padding(.horizontal, 7).padding(.vertical, 2.5).background(Capsule().fill(bg)).fixedSize(horizontal: true, vertical: false)
    }

    private func iconPill(_ text: String, systemImage: String, fg: Color, bg: Color) -> some View {
        HStack(spacing: 3.5) {
            Image(systemName: systemImage).font(.system(size: 9, weight: .semibold))
            Text(text).font(.system(size: 10, weight: .semibold)).lineLimit(1)
        }
        .foregroundStyle(fg).padding(.horizontal, 6.5).padding(.vertical, 2.5)
        .background(Capsule().fill(bg)).fixedSize(horizontal: true, vertical: false)
    }

    private func priorityColor(_ priority: EmailTaskAiPriority) -> Color {
        switch priority { case .urgent: palette.accentDanger; case .high: palette.accentWarning; case .normal: palette.accentPrimary }
    }

    private func ownerColor(_ owner: EmailTaskAiOwner) -> Color {
        switch owner { case .me: palette.accentPrimary; case .sender: palette.accentWarning; case .colleague: palette.accentAi }
    }
}
