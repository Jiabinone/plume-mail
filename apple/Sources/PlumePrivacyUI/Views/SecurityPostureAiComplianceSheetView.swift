#if canImport(AppKit)
import AppKit
#endif
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumePrivacyKit
import SwiftUI

/// 820×600 Bilingual IT Escalation, Vendor DMARC Fix & Executive Compliance Studio.
struct SecurityPostureAiComplianceSheetView: View {
    @Bindable var store: AppStore
    let auditReport: SecurityAuditReport?
    let stats: PrivacyShieldStats
    let policies: [DomainTrustPolicy]
    let initialDomain: String?
    let initialIntent: SecurityComplianceIntent
    let onOpenInCompose: (_ recipient: String, _ subject: String, _ body: String, _ targetLanguage: TranslationTargetLanguage) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var intent: SecurityComplianceIntent
    @State private var tone: SecurityComplianceTone = .formal
    @State private var selectedDomain: String
    @State private var targetLanguage: TranslationTargetLanguage
    @State private var recipientEmail: String
    @State private var customContext: String = ""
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
    @State private var didCopy: Bool = false
    @State private var generationTask: Task<Void, Never>? = nil
    @State private var copyResetTask: Task<Void, Never>? = nil

    private var localeCode: String { store.effectiveLocaleCode }
    private var uiLanguage: TranslationTargetLanguage { TranslationTargetLanguage.from(code: localeCode) }
    private var isAiLive: Bool { store.settings.ai.enabled }
    private var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }

    private var availableDomains: [String] {
        var seen = Set<String>()
        var list: [String] = []
        for f in auditReport?.findings ?? [] {
            if let dom = f.remediationDomain?.lowercased(), !dom.isEmpty, seen.insert(dom).inserted { list.append(dom) }
        }
        for p in policies {
            let dom = p.domain.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if !dom.isEmpty, seen.insert(dom).inserted { list.append(dom) }
        }
        if let initial = initialDomain?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
           !initial.isEmpty, seen.insert(initial).inserted {
            list.insert(initial, at: 0)
        }
        return list
    }

    private var privatePolicyNotes: [String] {
        policies.map(\.note).filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    private var factGuard: SecurityComplianceFactGuardReport {
        SecurityPostureAiEngine.verifyZeroLeakFactGuard(
            targetDomains: selectedDomain.isEmpty ? availableDomains : [selectedDomain],
            report: auditReport, privateNotes: privatePolicyNotes,
            subject: draftSubject, body: draftBody, localeCode: localeCode
        )
    }

    private func l(_ key: String) -> String { SecurityPostureAiL10n.string(key, localeCode: localeCode) }
    private func lf(_ key: String, _ args: CVarArg...) -> String {
        SecurityPostureAiL10n.formatArgs(key, localeCode: localeCode, arguments: args)
    }

    init(
        store: AppStore,
        auditReport: SecurityAuditReport?,
        stats: PrivacyShieldStats,
        policies: [DomainTrustPolicy],
        initialDomain: String?,
        initialIntent: SecurityComplianceIntent,
        onOpenInCompose: @escaping (_ recipient: String, _ subject: String, _ body: String, _ targetLanguage: TranslationTargetLanguage) -> Void
    ) {
        self.store = store
        self.auditReport = auditReport
        self.stats = stats
        self.policies = policies
        self.initialDomain = initialDomain
        self.initialIntent = initialIntent
        self.onOpenInCompose = onOpenInCompose

        let defaultDomain = initialDomain?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            ?? auditReport?.findings.first?.remediationDomain?.lowercased() ?? ""
        let defaultLang: TranslationTargetLanguage = AppLanguage.from(code: store.effectiveLocaleCode) == .zhHans ? .en : .zhHans
        _intent = State(initialValue: initialIntent)
        _selectedDomain = State(initialValue: defaultDomain)
        _targetLanguage = State(initialValue: defaultLang)
        _recipientEmail = State(initialValue: SecurityPostureAiEngine.suggestedRecipient(for: defaultDomain, intent: initialIntent))
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            hairlineDivider
            HStack(spacing: 0) {
                leftControlsPane.frame(width: 284).frame(maxHeight: .infinity)
                Rectangle().fill(palette.borderSubtle).frame(width: 1)
                rightDraftPane.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            hairlineDivider
            footerBar
        }
        .frame(width: 820, height: 600)
        .background(palette.canvasDetail)
        .onExitCommand { dismiss() }
        .task { triggerGenerate(forceRefresh: false) }
        .onDisappear {
            generationTask?.cancel(); generationTask = nil
            copyResetTask?.cancel(); copyResetTask = nil
        }
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "shield.checkered").font(.system(size: 14, weight: .semibold)).foregroundStyle(palette.accentAi)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(l("posture_ai.studio.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                    if hasDraft { sourceBadge }
                }
                Text(l("posture_ai.studio.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }
            Spacer(minLength: 8)
            Button { dismiss() } label: {
                Text(l("posture_ai.studio.close")).plumeFont(PlumeTypography.caption).fontWeight(.medium)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
    }

    private var sourceBadge: some View {
        let (label, fg, bg): (String, Color, Color) = if draftFromCache {
            (l("posture_ai.drawer.badge_cached"), palette.accentPrimary, palette.accentPrimarySoft)
        } else if isDemoActive && !isAiLive {
            (l("posture_ai.drawer.badge_demo"), palette.accentAi, palette.accentAiSoft)
        } else if !draftIsHeuristic && isAiLive {
            (l("posture_ai.drawer.badge_live"), palette.accentSuccess, palette.accentSuccessSoft)
        } else {
            (l("posture_ai.drawer.badge_heuristic"), palette.inkSecondary, palette.surfaceSubtle)
        }
        return pill(label, fg: fg, bg: bg)
    }

    // MARK: - Left Controls Pane

    private var leftControlsPane: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 11) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(l("posture_ai.studio.intent_label")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                    ForEach(SecurityComplianceIntent.allCases) { intentRow($0) }
                }

                VStack(alignment: .leading, spacing: 5) {
                    Text(l("posture_ai.studio.tone_label")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                    HStack(spacing: 5) {
                        ForEach(SecurityComplianceTone.allCases) { t in
                            let active = tone == t
                            Button {
                                tone = t
                                triggerGenerate(forceRefresh: false)
                            } label: {
                                Text(t.localizedTitle(localeCode: localeCode))
                                    .plumeFont(PlumeTypography.timestamp).fontWeight(active ? .semibold : .medium)
                                    .foregroundStyle(active ? palette.accentAi : palette.inkSecondary)
                                    .frame(maxWidth: .infinity).padding(.vertical, 5)
                                    .background(
                                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                            .fill(active ? palette.accentAiSoft : palette.surfaceCard)
                                            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(active ? palette.accentAi.opacity(0.35) : palette.borderSubtle, lineWidth: 1))
                                    )
                            }
                            .buttonStyle(PlumePressButtonStyle())
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(l("posture_ai.studio.domain_label")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                    Picker("", selection: $selectedDomain) {
                        Text(l("posture_ai.studio.domain_all")).tag("")
                        ForEach(availableDomains, id: \.self) { Text($0).tag($0) }
                    }
                    .labelsHidden()
                    .onChange(of: selectedDomain) { _, newDom in
                        recipientEmail = SecurityPostureAiEngine.suggestedRecipient(for: newDom, intent: intent)
                        triggerGenerate(forceRefresh: false)
                    }
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(l("posture_ai.studio.language_label")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                    Picker("", selection: $targetLanguage) {
                        ForEach(TranslationTargetLanguage.allCases) { Text($0.nativeName).tag($0) }
                    }
                    .labelsHidden()
                    .onChange(of: targetLanguage) { _, _ in triggerGenerate(forceRefresh: false) }
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(l("posture_ai.studio.recipient_label")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                    TextField(l("posture_ai.studio.recipient_placeholder"), text: $recipientEmail)
                        .textFieldStyle(.roundedBorder).font(.system(size: 11.5, design: .monospaced))
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(l("posture_ai.studio.context_label")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                    TextField(l("posture_ai.studio.context_placeholder"), text: $customContext)
                        .textFieldStyle(.roundedBorder).font(.system(size: 11.5))
                }

                Button { triggerGenerate(forceRefresh: true) } label: {
                    HStack(spacing: 5) {
                        if isGenerating { ProgressView().controlSize(.mini) }
                        else { Image(systemName: "sparkles").font(.system(size: 11, weight: .semibold)) }
                        Text(l(hasDraft ? "posture_ai.studio.regenerate" : "posture_ai.studio.generate")).frame(maxWidth: .infinity)
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: false))
                .disabled(isGenerating)
            }
            .padding(14)
        }
        .background(palette.surfaceSubtle.opacity(palette.isDark ? 0.32 : 0.48))
    }

    private func intentRow(_ item: SecurityComplianceIntent) -> some View {
        let active = intent == item
        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                intent = item
                recipientEmail = SecurityPostureAiEngine.suggestedRecipient(for: selectedDomain, intent: item)
            }
            triggerGenerate(forceRefresh: false)
        } label: {
            HStack(spacing: 7) {
                Image(systemName: item.systemImage).font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(active ? palette.accentAi : palette.inkSecondary)
                VStack(alignment: .leading, spacing: 1) {
                    Text(item.localizedTitle(localeCode: localeCode)).plumeFont(PlumeTypography.caption)
                        .fontWeight(active ? .semibold : .medium).foregroundStyle(palette.inkPrimary).lineLimit(1)
                    Text(item.localizedSubtitle(localeCode: localeCode)).plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary).lineLimit(2)
                }
                Spacer(minLength: 0)
            }
            .padding(8)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(active ? palette.accentAiSoft.opacity(0.65) : palette.surfaceCard)
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(active ? palette.accentAi.opacity(0.38) : palette.borderSubtle, lineWidth: 1))
            )
        }
        .buttonStyle(PlumePressButtonStyle())
    }

    // MARK: - Right Draft & Verification Pane

    private var rightDraftPane: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !isAiLive && !isDemoActive {
                HStack(spacing: 8) {
                    Image(systemName: "sparkles").font(.system(size: 11)).foregroundStyle(palette.accentAi)
                    Text(l("posture_ai.studio.ai_off_banner")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary).lineLimit(1)
                    Spacer()
                    Button(l("posture_ai.drawer.open_settings")) {
                        store.selectedSettingsTab = .ai
                        dismiss()
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                }
                .padding(7)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft.opacity(0.65)))
            }

            if let errorMessage, !errorMessage.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 11)).foregroundStyle(palette.accentWarning)
                    Text(errorMessage).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkPrimary).lineLimit(1)
                    Spacer()
                }
                .padding(7)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentWarningSoft))
            }

            if isGenerating && !hasDraft {
                VStack(spacing: 8) {
                    ProgressView().controlSize(.regular)
                    Text(l("posture_ai.studio.generating")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                HStack(spacing: 6) {
                    Text(l("posture_ai.studio.draft_heading")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                    Spacer()
                    pill(targetLanguage.nativeName, fg: palette.accentAi, bg: palette.accentAiSoft)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(l("posture_ai.studio.subject_label")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                    TextField("", text: $draftSubject)
                        .textFieldStyle(.plain).font(.system(size: 12, weight: .semibold)).foregroundStyle(palette.inkPrimary)
                        .padding(.horizontal, 8).padding(.vertical, 5).background(inputBox)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(l("posture_ai.studio.body_label")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                    TextEditor(text: $draftBody)
                        .font(.system(size: 12)).foregroundStyle(palette.inkPrimary).scrollContentBackground(.hidden)
                        .padding(6).background(inputBox).frame(minHeight: 165)
                }

                backTranslationCard
                factGuardStrip
            }
        }
        .padding(14)
    }

    private var backTranslationCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(l("posture_ai.studio.back_heading")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                pill(uiLanguage.nativeName, fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                Spacer()
                Button { Task { await refreshBackTranslation() } } label: {
                    HStack(spacing: 4) {
                        if isBackTranslating { ProgressView().controlSize(.mini) }
                        else { Image(systemName: "arrow.triangle.2.circlepath").font(.system(size: 10, weight: .semibold)) }
                        Text(l("posture_ai.studio.back_refresh"))
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .disabled(!hasDraft || isBackTranslating || targetLanguage == uiLanguage)
            }

            if isBackTranslating {
                Text(l("posture_ai.studio.back_loading")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
            } else if targetLanguage == uiLanguage {
                Text(lf("posture_ai.studio.back_same_lang", uiLanguage.nativeName)).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
            } else if backBody.isEmpty && backSubject.isEmpty {
                Text(l("posture_ai.studio.back_empty")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 4) {
                        if !backSubject.isEmpty {
                            Text(backSubject).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(palette.inkPrimary).textSelection(.enabled)
                        }
                        Text(backBody).font(.system(size: 11.5)).foregroundStyle(palette.inkSecondary).textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(8)
                }
                .frame(maxHeight: 112)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
        }
    }

    private var factGuardStrip: some View {
        let g = factGuard
        let hasLeak = !g.leakedPrivateNotes.isEmpty
        let fg: Color = hasLeak ? palette.accentDanger : (g.isClean ? palette.accentSuccess : palette.accentWarning)
        let bg: Color = hasLeak ? palette.accentDangerSoft : (g.isClean ? palette.accentSuccessSoft : palette.accentWarningSoft)

        return HStack(spacing: 8) {
            Image(systemName: hasLeak ? "exclamationmark.octagon.fill" : (g.isClean ? "checkmark.seal.fill" : "exclamationmark.triangle.fill"))
                .font(.system(size: 11.5, weight: .semibold)).foregroundStyle(fg)

            VStack(alignment: .leading, spacing: 3) {
                Text(hasLeak
                     ? lf("posture_ai.guard.leak_warning", Int64(g.leakedPrivateNotes.count))
                     : (g.isClean
                        ? lf("posture_ai.guard.clean", Int64(g.preservedCount), Int64(g.totalRequiredCount))
                        : lf("posture_ai.guard.facts_missing", Int64(g.preservedCount), Int64(g.totalRequiredCount))))
                    .plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(fg)

                HStack(spacing: 5) {
                    ForEach(g.requiredItems) { item in
                        pill("\(item.isPreserved ? "✓" : "!") \(item.label)",
                             fg: item.isPreserved ? palette.accentSuccess : palette.accentWarning,
                             bg: item.isPreserved ? palette.accentSuccessSoft : palette.accentWarningSoft)
                    }
                    pill("\(hasLeak ? "!" : "✓") \(l("posture_ai.guard.private_note_zero"))",
                         fg: hasLeak ? palette.accentDanger : palette.accentSuccess,
                         bg: hasLeak ? palette.accentDangerSoft : palette.accentSuccessSoft)
                }
            }
            Spacer(minLength: 4)
            if hasLeak {
                Button(l("posture_ai.guard.scrub_leaks")) {
                    draftSubject = SecurityPostureAiEngine.scrubLeakedNotes(in: draftSubject, privateNotes: privatePolicyNotes)
                    draftBody = SecurityPostureAiEngine.scrubLeakedNotes(in: draftBody, privateNotes: privatePolicyNotes)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .destructive, compact: true))
            }
        }
        .padding(8)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(bg.opacity(0.65))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(fg.opacity(0.3), lineWidth: 1))
        )
    }

    // MARK: - Footer

    private var footerBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Spacer()
            Button { copyBilingualMarkdown() } label: {
                Label(l(didCopy ? "posture_ai.studio.copied" : "posture_ai.studio.copy_bilingual"),
                      systemImage: didCopy ? "checkmark" : "doc.on.doc")
                    .plumeFont(PlumeTypography.caption).fontWeight(.medium)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(!hasDraft || !factGuard.leakedPrivateNotes.isEmpty)

            Button { onOpenInCompose(recipientEmail, draftSubject, draftBody, targetLanguage) } label: {
                Label(l("posture_ai.studio.open_compose"), systemImage: "paperplane.fill")
                    .plumeFont(PlumeTypography.caption).fontWeight(.semibold)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .disabled(!hasDraft || draftBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !factGuard.leakedPrivateNotes.isEmpty)
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.surfaceCard)
    }

    // MARK: - AI Draft Generation & Back-Translation

    private func triggerGenerate(forceRefresh: Bool) {
        generationTask?.cancel()
        errorMessage = nil

        let domArg: String? = selectedDomain.isEmpty ? nil : selectedDomain
        let chosenIntent = intent, chosenTone = tone, chosenLang = targetLanguage, extraCtx = customContext
        let cacheKey = SecurityPostureAiEngine.complianceCacheKey(
            report: auditReport, targetDomain: domArg, intent: chosenIntent, tone: chosenTone, targetLanguage: chosenLang
        )

        generationTask = Task { @MainActor in
            if !forceRefresh, extraCtx.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
               let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
               let cached = SecurityPostureAiEngine.decodeComplianceEnvelope(from: cachedJson),
               !(isAiLive && !isDemoActive && cached.isHeuristicFallback)
            {
                applyDraft(cached)
                return
            }

            isGenerating = true
            defer { isGenerating = false }

            if isAiLive {
                let instruction = SecurityPostureAiEngine.buildComplianceInstruction(
                    report: auditReport, stats: stats, policies: policies, targetDomain: domArg,
                    intent: chosenIntent, tone: chosenTone, targetLanguage: chosenLang, customContext: extraCtx
                )
                do {
                    let rawText: String
                    if let anchorId = resolveAnchorMessageId() {
                        rawText = try await store.client.aiDraftReply(messageId: anchorId, instruction: instruction, outputLanguage: chosenLang.aiLanguageCode).body
                    } else {
                        rawText = try await store.client.aiCompleteText(
                            system: chosenIntent.localizedTitle(localeCode: localeCode),
                            prompt: instruction,
                            scenario: "compose",
                            outputLanguage: chosenLang.aiLanguageCode,
                            responseFormat: "json",
                            glossary: nil
                        ).text
                    }
                    guard !Task.isCancelled else { return }

                    var parsed = SecurityPostureAiEngine.parseComplianceDraft(
                        rawText: rawText, report: auditReport, stats: stats, policies: policies,
                        targetDomain: domArg, intent: chosenIntent, tone: chosenTone, targetLanguage: chosenLang, uiLocaleCode: localeCode
                    )
                    applyDraft(parsed)
                    await refreshBackTranslation()
                    parsed.backTranslationSubject = backSubject
                    parsed.backTranslationBody = backBody
                    if extraCtx.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                       let encoded = SecurityPostureAiEngine.encodeComplianceEnvelope(parsed) {
                        try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
                    }
                    return
                } catch {
                    if !isDemoActive { errorMessage = error.localizedDescription }
                }
            }

            applyDraft(SecurityPostureAiEngine.heuristicComplianceDraft(
                report: auditReport, stats: stats, policies: policies, targetDomain: domArg,
                intent: chosenIntent, tone: chosenTone, targetLanguage: chosenLang, uiLocaleCode: localeCode, isDemo: isDemoActive
            ))
        }
    }

    private func applyDraft(_ draft: SecurityComplianceDraft) {
        draftSubject = draft.subject
        draftBody = draft.body
        backSubject = draft.backTranslationSubject ?? ""
        backBody = draft.backTranslationBody ?? ""
        if !draft.suggestedRecipient.isEmpty { recipientEmail = draft.suggestedRecipient }
        draftFromCache = draft.fromCache
        draftIsHeuristic = draft.isHeuristicFallback
        hasDraft = true
    }

    private func refreshBackTranslation() async {
        let subj = draftSubject.trimmingCharacters(in: .whitespacesAndNewlines)
        let body = draftBody.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty, targetLanguage != uiLanguage else { backSubject = ""; backBody = ""; return }
        if isAiLive {
            isBackTranslating = true
            defer { isBackTranslating = false }
            do {
                let res = try await store.client.aiTranslateText(subject: subj, body: body, targetLanguage: uiLanguage.aiLanguageCode)
                backSubject = res.translatedSubject
                backBody = res.translatedBody
                return
            } catch {
                if !isDemoActive { errorMessage = error.localizedDescription; return }
            }
        }
        let fallback = SecurityPostureAiEngine.heuristicComplianceDraft(
            report: auditReport, stats: stats, policies: policies,
            targetDomain: selectedDomain.isEmpty ? nil : selectedDomain,
            intent: intent, tone: tone, targetLanguage: targetLanguage, uiLocaleCode: localeCode, isDemo: isDemoActive
        )
        backSubject = fallback.backTranslationSubject ?? ""
        backBody = fallback.backTranslationBody ?? ""
    }

    private func copyBilingualMarkdown() {
        let draft = SecurityComplianceDraft(
            intent: intent, tone: tone, targetLanguage: targetLanguage,
            targetDomain: selectedDomain.isEmpty ? nil : selectedDomain,
            suggestedRecipient: recipientEmail, subject: draftSubject, body: draftBody,
            backTranslationSubject: backSubject.isEmpty ? nil : backSubject,
            backTranslationBody: backBody.isEmpty ? nil : backBody
        )
        let md = SecurityPostureAiEngine.exportBilingualComplianceMarkdown(draft: draft, factGuard: factGuard, localeCode: localeCode)
        #if canImport(AppKit)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(md, forType: .string)
        #endif
        didCopy = true
        copyResetTask?.cancel()
        copyResetTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(2.2))
            guard !Task.isCancelled else { return }
            didCopy = false
        }
    }

    private func resolveAnchorMessageId() -> String? {
        for f in auditReport?.findings ?? [] {
            if let msgId = f.messageId, store.messages.contains(where: { $0.id == msgId }) { return msgId }
        }
        return store.messages.first?.id
    }

    private var hairlineDivider: some View { Rectangle().fill(palette.borderSubtle).frame(height: 1) }

    private var inputBox: some View {
        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard)
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func pill(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text).font(.system(size: 10, weight: .semibold)).lineLimit(1).foregroundStyle(fg)
            .padding(.horizontal, 7).padding(.vertical, 2.5).background(Capsule().fill(bg)).fixedSize()
    }
}
