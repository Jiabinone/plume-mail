import AppKit
import PlumeAppCore
import PlumeModels
import PlumeProductivityKit
import SwiftUI

/// 820×580 Atelier modal sheet synthesizing Daily Briefing triage status into
/// cross-language Team Standup, Executive Rollup, Shift Handover, or Client Update emails
/// with Back-Translation Verification, Fact Guard, and 1-click Compose handoff.
package struct DailyBriefingAiHandoverSheetView: View {
    package let briefing: AiDailyBriefingResult
    package let handledIds: Set<String>
    @Binding package var format: BriefingHandoverFormat
    @Binding package var tone: BriefingHandoverTone
    @Binding package var scope: BriefingHandoverScope
    @Binding package var targetLanguage: TranslationTargetLanguage
    @Binding package var guidance: String
    @Binding package var draft: BriefingHandoverDraft?
    package let isGenerating: Bool
    package let errorMessage: String?
    package let isAiEnabled: Bool
    package let isDemoActive: Bool
    package let copiedHandover: Bool
    package let localeCode: String
    package let onGenerate: (Bool) -> Void
    package let onCopyUpdateMarkdown: (BriefingHandoverDraft) -> Void
    package let onCopyEmail: (BriefingHandoverDraft) -> Void
    package let onReinsertMissingFacts: ([String]) -> Void
    package let onOpenInCompose: (BriefingHandoverDraft) -> Void
    package let onOpenAiSettings: () -> Void
    package let onClose: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    package init(
        briefing: AiDailyBriefingResult,
        handledIds: Set<String>,
        format: Binding<BriefingHandoverFormat>,
        tone: Binding<BriefingHandoverTone>,
        scope: Binding<BriefingHandoverScope>,
        targetLanguage: Binding<TranslationTargetLanguage>,
        guidance: Binding<String>,
        draft: Binding<BriefingHandoverDraft?>,
        isGenerating: Bool,
        errorMessage: String?,
        isAiEnabled: Bool,
        isDemoActive: Bool,
        copiedHandover: Bool,
        localeCode: String,
        onGenerate: @escaping (Bool) -> Void,
        onCopyUpdateMarkdown: @escaping (BriefingHandoverDraft) -> Void,
        onCopyEmail: @escaping (BriefingHandoverDraft) -> Void,
        onReinsertMissingFacts: @escaping ([String]) -> Void,
        onOpenInCompose: @escaping (BriefingHandoverDraft) -> Void,
        onOpenAiSettings: @escaping () -> Void,
        onClose: @escaping () -> Void
    ) {
        self.briefing = briefing
        self.handledIds = handledIds
        self._format = format
        self._tone = tone
        self._scope = scope
        self._targetLanguage = targetLanguage
        self._guidance = guidance
        self._draft = draft
        self.isGenerating = isGenerating
        self.errorMessage = errorMessage
        self.isAiEnabled = isAiEnabled
        self.isDemoActive = isDemoActive
        self.copiedHandover = copiedHandover
        self.localeCode = localeCode
        self.onGenerate = onGenerate
        self.onCopyUpdateMarkdown = onCopyUpdateMarkdown
        self.onCopyEmail = onCopyEmail
        self.onReinsertMissingFacts = onReinsertMissingFacts
        self.onOpenInCompose = onOpenInCompose
        self.onOpenAiSettings = onOpenAiSettings
        self.onClose = onClose
    }

    private var nativeLanguage: TranslationTargetLanguage {
        TranslationTargetLanguage.from(code: localeCode)
    }

    private var progress: DailyBriefingProgress {
        DailyBriefingActionEngine.progress(for: briefing, handledIds: handledIds)
    }

    private func s(_ key: String) -> String {
        DailyBriefingAiBilingualL10n.string(key, localeCode: localeCode)
    }

    private func sf(_ key: String, _ args: CVarArg...) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        let locale = Locale(identifier: isZh ? "zh_Hans" : "en")
        return String(format: s(key), locale: locale, arguments: args)
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)
            controlsBar
            Divider().overlay(palette.borderSubtle)
            guidanceBar
            Divider().overlay(palette.borderSubtle)
            workspaceContent
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider().overlay(palette.borderSubtle)
            footerBar
        }
        .frame(width: 820, height: 580)
        .background(palette.canvasDetail)
        .task {
            if draft == nil && (isAiEnabled || isDemoActive) {
                onGenerate(false)
            }
        }
        .onChange(of: format) { _, _ in onGenerate(false) }
        .onChange(of: tone) { _, _ in onGenerate(false) }
        .onChange(of: scope) { _, _ in onGenerate(false) }
        .onChange(of: targetLanguage) { _, _ in onGenerate(false) }
    }

    // MARK: - Header & Controls

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "paperplane.circle.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 1.5) {
                HStack(spacing: 6) {
                    Text(s("briefing.bilingual.handover.title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                    pill(
                        sf("briefing.bilingual.handover.scope.counts", Int64(progress.remainingCount), Int64(progress.handledCount)),
                        fg: palette.inkSecondary,
                        bg: palette.surfaceSubtle
                    )
                }
                Text(s("briefing.bilingual.handover.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            Button(s("briefing.bilingual.handover.close"), action: onClose)
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
    }

    private var controlsBar: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: PlumeMetrics.space2) {
                Text(s("briefing.bilingual.handover.format_label"))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkSecondary)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(BriefingHandoverFormat.allCases) { item in
                            let selected = format == item
                            Button {
                                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                                    format = item
                                }
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: item.systemImage)
                                        .font(.system(size: 10.5, weight: .semibold))
                                    Text(item.title(localeCode: localeCode))
                                        .plumeFont(PlumeTypography.timestamp)
                                        .fontWeight(selected ? .semibold : .medium)
                                }
                                .foregroundStyle(selected ? palette.inkPrimary : palette.inkSecondary)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4.5)
                                .background(
                                    Capsule().fill(selected ? palette.accentPrimarySoft : palette.surfaceSubtle)
                                )
                                .overlay(
                                    Capsule().strokeBorder(
                                        selected ? palette.surfaceSelectionBorder : palette.borderSubtle,
                                        lineWidth: 1
                                    )
                                )
                            }
                            .buttonStyle(PlumePressButtonStyle())
                            .focusEffectDisabled()
                            .help(item.subtitle(localeCode: localeCode))
                            .fixedSize(horizontal: true, vertical: false)
                        }
                    }
                }
            }

            HStack(spacing: PlumeMetrics.space2) {
                Text(s("briefing.bilingual.handover.scope_label"))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkSecondary)

                HStack(spacing: 2) {
                    ForEach(BriefingHandoverScope.allCases) { item in
                        let selected = scope == item
                        Button {
                            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                                scope = item
                            }
                        } label: {
                            Text(item.title(localeCode: localeCode))
                                .plumeFont(PlumeTypography.timestamp)
                                .fontWeight(selected ? .semibold : .medium)
                                .foregroundStyle(selected ? palette.inkPrimary : palette.inkSecondary)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3.5)
                                .background(
                                    PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1)
                                        .fill(selected ? palette.surfaceCardElevated : Color.clear)
                                )
                        }
                        .buttonStyle(PlumePressButtonStyle())
                        .focusEffectDisabled()
                        .fixedSize(horizontal: true, vertical: false)
                    }
                }
                .padding(2)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))

                Spacer(minLength: PlumeMetrics.space2)

                tonePickerMenu
                languagePickerMenu
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.canvasList.opacity(0.65))
    }

    private var tonePickerMenu: some View {
        Menu {
            ForEach(BriefingHandoverTone.allCases) { item in
                Button {
                    tone = item
                } label: {
                    if tone == item {
                        Label(item.title(localeCode: localeCode), systemImage: "checkmark")
                    } else {
                        Text(item.title(localeCode: localeCode))
                    }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: tone.systemImage)
                    .font(.system(size: 10, weight: .semibold))
                Text(tone.title(localeCode: localeCode))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.medium)
                Image(systemName: "chevron.down")
                    .font(.system(size: 8.5, weight: .semibold))
            }
            .foregroundStyle(palette.inkPrimary)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize(horizontal: true, vertical: false)
        .help(s("briefing.bilingual.handover.tone_label"))
    }

    private var languagePickerMenu: some View {
        Menu {
            ForEach(TranslationTargetLanguage.allCases) { lang in
                Button {
                    targetLanguage = lang
                } label: {
                    if targetLanguage == lang {
                        Label(lang.nativeName, systemImage: "checkmark")
                    } else {
                        Text(lang.nativeName)
                    }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "globe")
                    .font(.system(size: 10, weight: .semibold))
                Text(targetLanguage.nativeName)
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                Image(systemName: "chevron.down")
                    .font(.system(size: 8.5, weight: .semibold))
            }
            .foregroundStyle(palette.inkPrimary)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize(horizontal: true, vertical: false)
        .help(s("briefing.bilingual.handover.lang_label"))
    }

    private var guidanceBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "text.bubble")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(palette.accentAi)

            TextField(s("briefing.bilingual.handover.guidance_placeholder"), text: $guidance)
                .textFieldStyle(.plain)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkPrimary)
                .onSubmit {
                    onGenerate(true)
                }

            Button {
                onGenerate(true)
            } label: {
                HStack(spacing: 5) {
                    if isGenerating {
                        ProgressView()
                            .controlSize(.small)
                            .scaleEffect(0.65)
                            .frame(width: 12, height: 12)
                    } else {
                        Image(systemName: "sparkles")
                            .font(.system(size: 10.5, weight: .semibold))
                    }
                    Text(s(draft == nil ? "briefing.bilingual.handover.generate" : "briefing.bilingual.handover.regenerate"))
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .disabled(isGenerating || (!isAiEnabled && !isDemoActive))
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, 8)
        .background(palette.surfaceSubtle.opacity(0.45))
    }

    // MARK: - Workspace Content

    @ViewBuilder
    private var workspaceContent: some View {
        if !isAiEnabled && !isDemoActive {
            aiDisabledView
        } else if isGenerating && draft == nil {
            VStack(spacing: PlumeMetrics.space3) {
                ProgressView().controlSize(.regular)
                Text(s("briefing.bilingual.handover.generating"))
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkSecondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let errorMessage, draft == nil {
            VStack(spacing: PlumeMetrics.space3) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(palette.accentDanger)
                Text(errorMessage)
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkPrimary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 420)
                Button(s("briefing.bilingual.drawer.retry")) { onGenerate(true) }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let activeDraft = draft {
            loadedDraftContent(activeDraft)
        } else {
            VStack(spacing: PlumeMetrics.space2) {
                Image(systemName: "sparkles.rectangle.stack")
                    .font(.system(size: 24, weight: .medium))
                    .foregroundStyle(palette.accentAi)
                Text(s("briefing.bilingual.handover.empty_title"))
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                Text(s("briefing.bilingual.handover.empty_subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 420)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func loadedDraftContent(_ activeDraft: BriefingHandoverDraft) -> some View {
        let liveGuard = DailyBriefingAiBilingualEngine.evaluateBriefingFactGuard(
            sourceBriefing: briefing,
            outputText: "\(activeDraft.subject)\n\(activeDraft.body)",
            handledIds: handledIds,
            scope: activeDraft.scope
        )
        return VStack(spacing: 0) {
            if let errorMessage {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(palette.accentDanger)
                    Text(errorMessage)
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(2)
                    Spacer()
                }
                .padding(.horizontal, PlumeMetrics.space4)
                .padding(.vertical, 5)
                .background(palette.accentDangerSoft)
                Divider().overlay(palette.borderSubtle)
            }

            HStack(spacing: 0) {
                targetDraftPane(activeDraft)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                Divider().overlay(palette.borderSubtle)
                backTranslationPane(activeDraft)
                    .frame(width: 310)
                    .frame(maxHeight: .infinity)
                    .background(palette.canvasList.opacity(0.55))
            }

            Divider().overlay(palette.borderSubtle)
            factGuardBar(liveGuard)
        }
    }

    private func targetDraftPane(_ activeDraft: BriefingHandoverDraft) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Text(sf("briefing.bilingual.handover.draft_pane", activeDraft.targetLanguage.nativeName))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)

                    if activeDraft.isDemo {
                        pill(s("briefing.bilingual.drawer.badge.demo"), fg: palette.accentWarning, bg: palette.accentWarningSoft)
                    } else if activeDraft.fromCache {
                        pill(s("briefing.bilingual.drawer.badge.cached"), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                    } else {
                        pill(s("briefing.bilingual.drawer.badge.live"), fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
                    }

                    if isGenerating {
                        ProgressView().controlSize(.small).scaleEffect(0.65)
                    }

                    Spacer()

                    Button {
                        onCopyEmail(activeDraft)
                    } label: {
                        Label(s("briefing.bilingual.handover.copy_email"), systemImage: "doc.on.doc")
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                }

                Text(s("briefing.bilingual.handover.field_subject"))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkSecondary)

                TextField(
                    "",
                    text: Binding(
                        get: { draft?.subject ?? "" },
                        set: { draft?.subject = $0 }
                    )
                )
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 12, weight: .medium))

                Text(s("briefing.bilingual.handover.field_body"))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkSecondary)

                TextEditor(
                    text: Binding(
                        get: { draft?.body ?? "" },
                        set: { draft?.body = $0 }
                    )
                )
                .font(.system(size: 12))
                .scrollContentBackground(.hidden)
                .padding(7)
                .frame(minHeight: 195, maxHeight: 245)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
            .padding(PlumeMetrics.space3 + 2)
        }
    }

    private func backTranslationPane(_ activeDraft: BriefingHandoverDraft) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 5) {
                    Image(systemName: "character.bubble")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(palette.accentAi)
                    Text(sf("briefing.bilingual.handover.back_pane", nativeLanguage.nativeName))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                }

                Text(activeDraft.backTranslation)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 0.75))

                if !activeDraft.keyCallouts.isEmpty {
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 5) {
                            Image(systemName: "sparkles")
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(palette.accentPrimary)
                            Text(s("briefing.bilingual.handover.callouts_title"))
                                .plumeFont(PlumeTypography.timestamp)
                                .fontWeight(.semibold)
                                .foregroundStyle(palette.inkPrimary)
                        }
                        ForEach(activeDraft.keyCallouts, id: \.self) { bullet in
                            HStack(alignment: .top, spacing: 5) {
                                Text("•")
                                    .plumeFont(PlumeTypography.timestamp)
                                    .foregroundStyle(palette.accentAi)
                                Text(bullet)
                                    .plumeFont(PlumeTypography.timestamp)
                                    .foregroundStyle(palette.inkSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    .padding(9)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft.opacity(0.45)))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.accentAi.opacity(0.22), lineWidth: 0.75))
                }
            }
            .padding(PlumeMetrics.space3 + 2)
        }
    }

    private func factGuardBar(_ guardReport: BriefingFactGuardReport) -> some View {
        let total = guardReport.checkedTokens.count
        let tint = guardReport.isClean ? palette.accentSuccess : palette.accentWarning
        let statusText: String = total == 0
            ? s("briefing.bilingual.guard.none")
            : (guardReport.isClean
                ? sf("briefing.bilingual.guard.clean", Int64(guardReport.preservedCount), Int64(total))
                : sf("briefing.bilingual.guard.missing", Int64(guardReport.missingTokens.count)))

        return HStack(spacing: 8) {
            Image(systemName: guardReport.isClean ? "checkmark.shield.fill" : "exclamationmark.triangle.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(tint)
            Text(s("briefing.bilingual.guard.title"))
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkPrimary)
            Text(statusText)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(tint)
                .lineLimit(1)

            if !guardReport.missingTokens.isEmpty {
                PlumeFlowLayout(horizontalSpacing: 4, verticalSpacing: 4) {
                    ForEach(guardReport.missingTokens.prefix(6), id: \.self) { token in
                        Text(token)
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(palette.accentWarning)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(Capsule().fill(palette.accentWarningSoft))
                    }
                }
            }

            Spacer(minLength: 4)

            if !guardReport.missingTokens.isEmpty {
                Button(s("briefing.bilingual.guard.reinsert")) {
                    onReinsertMissingFacts(guardReport.missingTokens)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, 7)
        .background(palette.surfaceSubtle.opacity(0.65))
    }

    private var aiDisabledView: some View {
        VStack(spacing: PlumeMetrics.space3) {
            Image(systemName: "sparkles")
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(palette.accentAi)
            Text(s("briefing.bilingual.disabled.title"))
                .plumeFont(PlumeTypography.cardTitle)
                .foregroundStyle(palette.inkPrimary)
            Text(s("briefing.bilingual.disabled.subtitle"))
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)
            Button(s("briefing.bilingual.disabled.action"), action: onOpenAiSettings)
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(PlumeMetrics.space5)
    }

    private var footerBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            if let activeDraft = draft {
                Button {
                    onCopyUpdateMarkdown(activeDraft)
                } label: {
                    Label(
                        s(copiedHandover ? "briefing.bilingual.handover.copied_update" : "briefing.bilingual.handover.copy_update"),
                        systemImage: copiedHandover ? "checkmark" : "doc.on.clipboard"
                    )
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }

            Spacer(minLength: PlumeMetrics.space2)

            if let activeDraft = draft {
                Button {
                    onOpenInCompose(activeDraft)
                } label: {
                    Label(s("briefing.bilingual.handover.open_compose"), systemImage: "paperplane.fill")
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasList)
    }

    private func pill(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(fg)
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(Capsule().fill(bg))
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
    }
}
