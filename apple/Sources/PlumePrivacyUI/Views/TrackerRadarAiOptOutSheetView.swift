import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumePrivacyKit
import SwiftUI

/// 820×580 Cross-Language Privacy Opt-Out & Tracking Objection Studio.
package struct TrackerRadarAiOptOutSheetView: View {
    @Bindable package var store: AppStore
    package let report: TrackerRadarReport
    package let initialTarget: TrackerRadarOptOutTarget
    package let anchorMessageId: String?
    package let onOpenInCompose: (
        _ recipient: String,
        _ subject: String,
        _ body: String,
        _ targetLanguage: TranslationTargetLanguage
    ) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var selectedHost: String
    @State private var selectedFramework: TrackerOptOutFramework
    @State private var targetLanguage: TranslationTargetLanguage
    @State private var recipientEmail: String
    @State private var userNote: String = ""

    @State private var draftSubject: String = ""
    @State private var draftBody: String = ""
    @State private var backSubject: String = ""
    @State private var backBody: String = ""
    @State private var hasDraft: Bool = false
    @State private var draftFromCache: Bool = false
    @State private var draftIsHeuristic: Bool = true

    @State private var isGenerating: Bool = false
    @State private var isBackTranslating: Bool = false
    @State private var errorMessage: String? = nil
    @State private var didCopyAll: Bool = false
    @State private var generationTask: Task<Void, Never>? = nil
    @State private var copyResetTask: Task<Void, Never>? = nil

    private var localeCode: String { store.effectiveLocaleCode }
    private var uiLanguage: TranslationTargetLanguage { TranslationTargetLanguage.from(code: localeCode) }
    private var isAiLive: Bool { store.settings.ai.enabled }
    private var isDemoActive: Bool {
        report.isDemoSample || store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }

    private var selectedTarget: TrackerRadarOptOutTarget {
        if let matched = report.hosts.first(where: { $0.host == selectedHost }) {
            return TrackerRadarOptOutTarget(hostItem: matched)
        }
        return initialTarget
    }

    private var evidenceGuard: TrackerAiEvidenceGuardReport {
        TrackerRadarAiEngine.verifyEvidencePreservation(
            host: selectedTarget.host,
            vendorName: selectedTarget.displayVendorName(localeCode: localeCode),
            blockedCount: selectedTarget.blockedCount,
            subject: draftSubject,
            body: draftBody,
            localeCode: localeCode
        )
    }

    package init(
        store: AppStore,
        report: TrackerRadarReport,
        initialTarget: TrackerRadarOptOutTarget,
        anchorMessageId: String?,
        onOpenInCompose: @escaping (
            _ recipient: String,
            _ subject: String,
            _ body: String,
            _ targetLanguage: TranslationTargetLanguage
        ) -> Void
    ) {
        self.store = store
        self.report = report
        self.initialTarget = initialTarget
        self.anchorMessageId = anchorMessageId
        self.onOpenInCompose = onOpenInCompose

        let defaultLang = TrackerRadarAiEngine.defaultTargetLanguage(for: store.effectiveLocaleCode)
        let defaultFw = TrackerOptOutFramework.defaultFramework(
            for: initialTarget.category,
            targetLanguage: defaultLang
        )
        let initialRecipient = TrackerRadarAiEngine.suggestedPrivacyRecipient(
            host: initialTarget.host,
            vendorName: initialTarget.vendorName
        )
        _selectedHost = State(initialValue: initialTarget.host)
        _selectedFramework = State(initialValue: defaultFw)
        _targetLanguage = State(initialValue: defaultLang)
        _recipientEmail = State(initialValue: initialRecipient)
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            hairlineDivider
            controlsBar
            hairlineDivider
            workspaceContent
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            hairlineDivider
            footerBar
        }
        .frame(width: 820, height: 580)
        .background(palette.canvasDetail)
        .onExitCommand { dismiss() }
        .task(id: initialTarget.id) {
            triggerGenerate(forceRefresh: false)
        }
        .onChange(of: selectedHost) { _, _ in
            let tgt = selectedTarget
            recipientEmail = TrackerRadarAiEngine.suggestedPrivacyRecipient(
                host: tgt.host,
                vendorName: tgt.vendorName
            )
            triggerGenerate(forceRefresh: false)
        }
        .onDisappear {
            generationTask?.cancel()
            generationTask = nil
            copyResetTask?.cancel()
            copyResetTask = nil
        }
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "shield.lefthalf.filled.badge.checkmark")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(l("tracker_ai.studio.title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)

                    if hasDraft {
                        draftSourceBadge
                    }
                }
                Text(l("tracker_ai.studio.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            Button { dismiss() } label: {
                Text(l("tracker_ai.studio.close"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.canvasDetail)
    }

    private var draftSourceBadge: some View {
        let key: String
        let fg: Color
        let bg: Color
        if draftFromCache {
            key = "tracker_ai.studio.badge.cached"
            fg = palette.accentPrimary
            bg = palette.accentPrimarySoft
        } else if isDemoActive && !isAiLive {
            key = "tracker_ai.studio.badge.demo"
            fg = palette.accentAi
            bg = palette.accentAiSoft
        } else if !draftIsHeuristic && isAiLive {
            key = "tracker_ai.studio.badge.live"
            fg = palette.accentSuccess
            bg = palette.accentSuccessSoft
        } else {
            key = "tracker_ai.studio.badge.heuristic"
            fg = palette.accentWarning
            bg = palette.accentWarningSoft
        }
        return TrackerRadarBadgePill(text: l(key), fg: fg, bg: bg)
    }

    // MARK: - Controls

    private var controlsBar: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: PlumeMetrics.space2 + 2) {
                HStack(spacing: 5) {
                    Text(l("tracker_ai.studio.host_label"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                    Picker("", selection: $selectedHost) {
                        if report.hosts.isEmpty {
                            Text(initialTarget.host).tag(initialTarget.host)
                        } else {
                            ForEach(report.hosts) { host in
                                Text("\(host.host) (\(host.displayVendorName(localeCode: localeCode)) · \(host.blockedCount))")
                                    .tag(host.host)
                            }
                        }
                    }
                    .labelsHidden()
                    .controlSize(.small)
                    .frame(maxWidth: 280)
                }

                HStack(spacing: 5) {
                    Text(l("tracker_ai.studio.language_label"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                    Picker("", selection: $targetLanguage) {
                        ForEach(TranslationTargetLanguage.allCases) { lang in
                            Text(lang.nativeName).tag(lang)
                        }
                    }
                    .labelsHidden()
                    .controlSize(.small)
                    .frame(width: 112)
                    .onChange(of: targetLanguage) { _, _ in
                        triggerGenerate(forceRefresh: false)
                    }
                }

                HStack(spacing: 5) {
                    Text(l("tracker_ai.studio.recipient_label")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                    TextField("privacy@...", text: $recipientEmail)
                        .textFieldStyle(.plain)
                        .font(.system(size: 11.5, design: .monospaced))
                        .padding(.horizontal, 7).padding(.vertical, 4)
                        .background(cardInputBackground)
                }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    Text(l("tracker_ai.studio.framework_label")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).padding(.trailing, 2)
                    ForEach(TrackerOptOutFramework.allCases) { fw in frameworkChip(fw) }
                    Spacer(minLength: 8)
                    Text(lf("tracker_ai.studio.host_hits", Int64(selectedTarget.blockedCount), Int64(selectedTarget.messageCount)))
                        .font(.system(size: 10.5, weight: .medium).monospacedDigit()).foregroundStyle(palette.inkSecondary)
                }
            }

            HStack(spacing: PlumeMetrics.space2) {
                TextField(l("tracker_ai.studio.note_placeholder"), text: $userNote)
                    .textFieldStyle(.plain).font(.system(size: 11.5))
                    .padding(.horizontal, 8).padding(.vertical, 5)
                    .background(cardInputBackground)

                Button { refreshBackTranslationOnly() } label: {
                    HStack(spacing: 4) {
                        if isBackTranslating {
                            ProgressView().controlSize(.mini).scaleEffect(0.72).frame(width: 11, height: 11)
                        } else {
                            Image(systemName: "arrow.triangle.2.circlepath").font(.system(size: 10.5, weight: .semibold))
                        }
                        Text(l("tracker_ai.studio.refresh_back")).plumeFont(PlumeTypography.caption).fontWeight(.medium).lineLimit(1)
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .disabled(!hasDraft || isGenerating || isBackTranslating || targetLanguage == uiLanguage)
                .fixedSize()

                Button { triggerGenerate(forceRefresh: true) } label: {
                    HStack(spacing: 5) {
                        if isGenerating {
                            ProgressView().controlSize(.mini).scaleEffect(0.72).frame(width: 11, height: 11)
                        } else {
                            Image(systemName: "sparkles").font(.system(size: 11, weight: .semibold))
                        }
                        Text(l(hasDraft ? "tracker_ai.studio.regenerate" : "tracker_ai.studio.generate")).plumeFont(PlumeTypography.caption).fontWeight(.semibold).lineLimit(1)
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .disabled(isGenerating)
                .fixedSize()
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.surfaceSubtle.opacity(palette.isDark ? 0.35 : 0.5))
    }

    private func frameworkChip(_ fw: TrackerOptOutFramework) -> some View {
        let isActive = selectedFramework == fw
        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                selectedFramework = fw
            }
            triggerGenerate(forceRefresh: false)
        } label: {
            HStack(spacing: 4.5) {
                Image(systemName: fw.systemImage)
                    .font(.system(size: 10, weight: .semibold))
                Text(fw.localizedTitle(localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(isActive ? .semibold : .medium)
                    .lineLimit(1)
            }
            .foregroundStyle(isActive ? palette.accentAi : palette.inkSecondary)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(Capsule().fill(isActive ? palette.accentAiSoft : palette.surfaceCard))
            .overlay(
                Capsule().strokeBorder(
                    isActive ? palette.accentAi.opacity(0.42) : palette.borderSubtle,
                    lineWidth: 1
                )
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .help(fw.localizedSubtitle(localeCode: localeCode))
    }

    // MARK: - Dual-Pane Workspace

    @ViewBuilder
    private var workspaceContent: some View {
        VStack(spacing: 0) {
            if !isAiLive && !isDemoActive {
                HStack(spacing: 8) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(palette.accentAi)
                    Text(l("tracker_ai.studio.ai_off_banner"))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)
                    Spacer(minLength: 8)
                    Button(l("tracker_ai.drawer.open_settings")) {
                        store.selectedSettingsTab = .ai
                        dismiss()
                        openSettings()
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    .fixedSize()
                }
                .padding(.horizontal, PlumeMetrics.space4)
                .padding(.vertical, 6)
                .background(palette.accentAiSoft.opacity(0.75))
                hairlineDivider
            }

            if let errorMessage, !errorMessage.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(palette.accentWarning)
                    Text(errorMessage)
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                    Spacer()
                }
                .padding(.horizontal, PlumeMetrics.space4)
                .padding(.vertical, 5)
                .background(palette.accentWarningSoft)
                hairlineDivider
            }

            if isGenerating && !hasDraft {
                VStack(spacing: PlumeMetrics.space2) {
                    ProgressView().controlSize(.regular)
                    Text(l("tracker_ai.studio.generating"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                HStack(spacing: 0) {
                    targetDraftPane
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    Rectangle().fill(palette.borderSubtle).frame(width: 1)
                    backTranslationPane
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
    }

    private var targetDraftPane: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: 6) {
                Text(l("tracker_ai.studio.draft_pane"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkSecondary)
                Spacer(minLength: 4)
                TrackerRadarBadgePill(
                    text: targetLanguage.nativeName,
                    fg: palette.accentAi,
                    bg: palette.accentAiSoft
                )
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(l("tracker_ai.studio.subject_label")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                TextField("", text: $draftSubject)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(palette.inkPrimary)
                    .padding(.horizontal, 8).padding(.vertical, 5)
                    .background(cardInputBackground)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(l("tracker_ai.studio.body_label")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                TextEditor(text: $draftBody)
                    .font(.system(size: 12))
                    .foregroundStyle(palette.inkPrimary)
                    .scrollContentBackground(.hidden)
                    .padding(6)
                    .background(cardInputBackground)
            }
        }
        .padding(PlumeMetrics.space3)
    }

    private var cardInputBackground: some View {
        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
            .fill(palette.surfaceCard)
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private var backTranslationPane: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: 6) {
                Text(l("tracker_ai.studio.back_pane"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkSecondary)
                Spacer(minLength: 4)
                TrackerRadarBadgePill(
                    text: uiLanguage.nativeName,
                    fg: palette.accentPrimary,
                    bg: palette.accentPrimarySoft
                )
            }

            if isBackTranslating {
                HStack(spacing: 6) {
                    ProgressView().controlSize(.mini)
                    Text(l("tracker_ai.studio.back_loading"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            } else if targetLanguage == uiLanguage && backBody.isEmpty {
                Text(lf("tracker_ai.studio.back_same_lang", uiLanguage.nativeName))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            } else if backBody.isEmpty && backSubject.isEmpty {
                Text(l("tracker_ai.studio.back_empty"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                        if !backSubject.isEmpty {
                            Text(backSubject)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(palette.inkPrimary)
                                .textSelection(.enabled)
                        }
                        Text(backBody)
                            .font(.system(size: 12))
                            .foregroundStyle(palette.inkSecondary)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                }
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
        }
        .padding(PlumeMetrics.space3)
    }

    // MARK: - Footer & Evidence Guard

    private var footerBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            if hasDraft {
                evidenceGuardPill
            }

            Spacer(minLength: PlumeMetrics.space2)

            Button { copySubjectAndBody() } label: {
                Label(
                    l(didCopyAll ? "tracker_ai.studio.copied_all" : "tracker_ai.studio.copy_all"),
                    systemImage: didCopyAll ? "checkmark" : "doc.on.doc"
                )
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.medium)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(!hasDraft)

            Button {
                onOpenInCompose(recipientEmail, draftSubject, draftBody, targetLanguage)
            } label: {
                Label(l("tracker_ai.studio.open_compose"), systemImage: "paperplane.fill")
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .disabled(!hasDraft || draftBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.surfaceCard)
    }

    private var evidenceGuardPill: some View {
        let guardResult = evidenceGuard
        let ok = guardResult.isVerified
        let fg = ok ? palette.accentSuccess : palette.accentWarning
        let bg = ok ? palette.accentSuccessSoft : palette.accentWarningSoft
        let label = ok
            ? l("tracker_ai.guard.verified")
            : lf("tracker_ai.guard.warning_prefix", guardResult.warnings.joined(separator: ", "))

        return HStack(spacing: 4) {
            Image(systemName: ok ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                .font(.system(size: 10, weight: .semibold))
            Text(label)
                .plumeFont(PlumeTypography.badgeCount)
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .foregroundStyle(fg)
        .padding(.horizontal, 8)
        .padding(.vertical, 3.5)
        .background(Capsule().fill(bg))
        .overlay(Capsule().strokeBorder(fg.opacity(0.28), lineWidth: 1))
    }

    private var hairlineDivider: some View {
        Rectangle().fill(palette.borderSubtle).frame(height: 1)
    }

    // MARK: - AI Pipeline & SQLite Cache

    private func triggerGenerate(forceRefresh: Bool) {
        generationTask?.cancel()
        errorMessage = nil

        let target = selectedTarget
        let vendorLabel = target.displayVendorName(localeCode: localeCode)
        let fw = selectedFramework
        let lang = targetLanguage
        let uiLang = uiLanguage
        let note = userNote
        let cacheKey = TrackerRadarAiEngine.optOutCacheKey(
            host: target.host,
            vendorName: vendorLabel,
            blockedCount: target.blockedCount,
            framework: fw,
            targetLanguage: lang
        )

        generationTask = Task { @MainActor in
            if !forceRefresh,
               note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
               let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
               let cached = TrackerRadarAiEngine.decodeOptOutDraft(from: cachedJson),
               !(isAiLive && !isDemoActive && cached.isHeuristicFallback)
            {
                applyDraft(cached)
                return
            }

            if isDemoActive || !isAiLive {
                let offline = makeOfflineDraft(
                    target: target,
                    framework: fw,
                    language: lang,
                    backLanguage: uiLang,
                    note: note,
                    isDemo: isDemoActive
                )
                applyDraft(offline)
                if note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                   let encoded = TrackerRadarAiEngine.encodeOptOutDraft(offline) {
                    try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
                }
                return
            }

            isGenerating = true
            defer { isGenerating = false }

            let prompt = TrackerRadarAiEngine.buildOptOutPrompt(
                host: target.host,
                vendorName: vendorLabel,
                category: target.category,
                blockedCount: target.blockedCount,
                messageCount: target.messageCount,
                framework: fw,
                targetLanguage: lang,
                backTranslationLanguage: uiLang,
                userNote: note
            )

            do {
                let rawBody: String
                let rawSubject: String?
                if let anchorMessageId {
                    let res = try await store.client.aiDraftReply(
                        messageId: anchorMessageId,
                        instruction: prompt,
                        outputLanguage: lang.aiLanguageCode
                    )
                    rawBody = res.body
                    rawSubject = res.subject
                } else {
                    let res = try await store.client.aiCompleteText(
                        system: "Privacy Opt-Out Notice",
                        prompt: prompt,
                        scenario: "compose",
                        outputLanguage: lang.aiLanguageCode,
                        responseFormat: "json"
                    )
                    rawBody = res.text
                    rawSubject = ""
                }

                guard !Task.isCancelled else { return }
                var parsed = TrackerRadarAiEngine.parseOptOutResponse(
                    rawBody: rawBody,
                    rawSubject: rawSubject,
                    host: target.host,
                    vendorName: vendorLabel,
                    category: target.category,
                    blockedCount: target.blockedCount,
                    messageCount: target.messageCount,
                    framework: fw,
                    targetLanguage: lang,
                    backTranslationLanguage: uiLang,
                    localeCode: localeCode
                )

                if lang != uiLang && (parsed.backTranslationBody?.isEmpty ?? true) {
                    isBackTranslating = true
                    defer { isBackTranslating = false }
                    if let back = try? await store.client.aiTranslateText(
                        subject: parsed.subject,
                        body: parsed.body,
                        targetLanguage: uiLang.aiLanguageCode
                    ), !Task.isCancelled {
                        parsed.backTranslationSubject = back.translatedSubject
                        parsed.backTranslationBody = back.translatedBody
                    }
                }

                applyDraft(parsed)
                if note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                   let encoded = TrackerRadarAiEngine.encodeOptOutDraft(parsed) {
                    try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
                }
            } catch {
                guard !Task.isCancelled else { return }
                errorMessage = error.localizedDescription
                applyDraft(
                    makeOfflineDraft(
                        target: target,
                        framework: fw,
                        language: lang,
                        backLanguage: uiLang,
                        note: note,
                        isDemo: false
                    )
                )
            }
        }
    }

    private func refreshBackTranslationOnly() {
        guard hasDraft, targetLanguage != uiLanguage else { return }
        if isDemoActive || !isAiLive {
            let offline = makeOfflineDraft(
                target: selectedTarget,
                framework: selectedFramework,
                language: targetLanguage,
                backLanguage: uiLanguage,
                note: userNote,
                isDemo: isDemoActive
            )
            backSubject = offline.backTranslationSubject ?? ""
            backBody = offline.backTranslationBody ?? ""
            return
        }

        isBackTranslating = true
        Task { @MainActor in
            defer { isBackTranslating = false }
            if let back = try? await store.client.aiTranslateText(
                subject: draftSubject,
                body: draftBody,
                targetLanguage: uiLanguage.aiLanguageCode
            ) {
                backSubject = back.translatedSubject
                backBody = back.translatedBody
            }
        }
    }

    private func makeOfflineDraft(
        target: TrackerRadarOptOutTarget,
        framework: TrackerOptOutFramework,
        language: TranslationTargetLanguage,
        backLanguage: TranslationTargetLanguage,
        note: String,
        isDemo: Bool
    ) -> TrackerAiOptOutDraft {
        TrackerRadarAiEngine.heuristicOptOutDraft(
            host: target.host,
            vendorName: target.displayVendorName(localeCode: localeCode),
            category: target.category,
            blockedCount: target.blockedCount,
            messageCount: target.messageCount,
            framework: framework,
            targetLanguage: language,
            backTranslationLanguage: backLanguage,
            userNote: note,
            localeCode: localeCode,
            isDemo: isDemo
        )
    }

    private func applyDraft(_ draft: TrackerAiOptOutDraft) {
        recipientEmail = draft.suggestedRecipient
        draftSubject = draft.subject
        draftBody = draft.body
        backSubject = draft.backTranslationSubject ?? ""
        backBody = draft.backTranslationBody ?? ""
        draftFromCache = draft.fromCache
        draftIsHeuristic = draft.isHeuristicFallback
        hasDraft = true
    }

    private func copySubjectAndBody() {
        let combined = "\(draftSubject)\n\n\(draftBody)"
        store.copyWithToast(value: combined, label: l("tracker_ai.studio.toast_copied"))
        copyResetTask?.cancel()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { didCopyAll = true }
        copyResetTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.8))
            guard !Task.isCancelled else { return }
            PlumeMotion.perform(PlumeMotion.hover, reduceMotion: reduceMotion) { didCopyAll = false }
        }
    }

    private func l(_ key: String) -> String {
        TrackerRadarAiL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        TrackerRadarAiL10n.formatArgs(key, localeCode: localeCode, arguments: args)
    }
}
