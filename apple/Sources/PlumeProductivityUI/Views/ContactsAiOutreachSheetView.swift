import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeProductivityKit
import SwiftUI

/// Dedicated 840×600 AI Bilingual Outreach & Warm Intro Studio sheet:
/// recipient/domain/group selector, scenario & tone controls, 7-language generator,
/// side-by-side target draft & mother-tongue back-translation, live Fact Guard, and Compose handoff.
struct ContactsAiOutreachSheetView: View {
    @Bindable var store: AppStore
    let availableContacts: [DirectoryContactRecord]
    let domainGroups: [ContactDomainGroup]
    let customGroups: [ContactGroupRecord]
    let isDemoActive: Bool
    let onOpenAiSettings: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openWindow) private var openWindow
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var currentTarget: ContactsAiOutreachTarget
    @State private var scenario: ContactsAiOutreachScenario
    @State private var tone: ContactsAiOutreachTone = .warmProfessional
    @State private var targetLanguage: TranslationTargetLanguage
    @State private var talkingPoints: String = ""
    @State private var draft: ContactsAiOutreachDraft? = nil
    @State private var isGenerating: Bool = false
    @State private var errorMessage: String? = nil
    @State private var generationTask: Task<Void, Never>? = nil

    init(
        store: AppStore, initialTarget: ContactsAiOutreachTarget,
        availableContacts: [DirectoryContactRecord], domainGroups: [ContactDomainGroup],
        customGroups: [ContactGroupRecord], isDemoActive: Bool, onOpenAiSettings: @escaping () -> Void
    ) {
        self.store = store
        self.availableContacts = availableContacts
        self.domainGroups = domainGroups
        self.customGroups = customGroups
        self.isDemoActive = isDemoActive
        self.onOpenAiSettings = onOpenAiSettings
        _currentTarget = State(initialValue: initialTarget)
        _scenario = State(initialValue: initialTarget.isGroup ? .groupAnnouncement : .warmCheckIn)
        _targetLanguage = State(initialValue: initialTarget.suggestedLanguage)
    }

    private var localeCode: String { store.effectiveLocaleCode }
    private var nativeLanguage: TranslationTargetLanguage { TranslationTargetLanguage.from(code: localeCode) }
    private func s(_ key: String) -> String { ContactsAiStrategistL10n.string(key, localeCode: localeCode) }
    private func sf(_ key: String, _ args: CVarArg...) -> String {
        String(format: ContactsAiStrategistL10n.string(key, localeCode: localeCode), locale: Locale(identifier: localeCode), arguments: args)
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)
            targetStrip
            Divider().overlay(palette.borderSubtle)
            controlsBar
            Divider().overlay(palette.borderSubtle)
            talkingPointsBar
            Divider().overlay(palette.borderSubtle)
            mainContent.frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider().overlay(palette.borderSubtle)
            footerBar
        }
        .frame(width: 840, height: 600)
        .background(palette.canvasDetail)
        .task { triggerGeneration(forceRefresh: false) }
        .onChange(of: scenario) { _, _ in triggerGeneration(forceRefresh: false) }
        .onChange(of: tone) { _, _ in triggerGeneration(forceRefresh: false) }
        .onChange(of: targetLanguage) { _, _ in triggerGeneration(forceRefresh: false) }
        .onChange(of: currentTarget.id) { _, _ in triggerGeneration(forceRefresh: false) }
        .onDisappear { generationTask?.cancel() }
    }

    // MARK: - Header & Strips

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "globe").font(.system(size: 13.5, weight: .semibold)).foregroundStyle(palette.accentAi)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 1.5) {
                Text(s("contacts_ai.outreach.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary).lineLimit(1)
                Text(s("contacts_ai.outreach.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }
            Spacer(minLength: PlumeMetrics.space2)
            Button(s("contacts_ai.outreach.close")) { dismiss() }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
    }

    private var targetStrip: some View {
        HStack(spacing: 8) {
            Text(s("contacts_ai.outreach.target_label")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkSecondary)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 5) {
                    if currentTarget.recipients.isEmpty {
                        pill(currentTarget.title, fg: palette.accentAi, bg: palette.accentAiSoft)
                    } else {
                        ForEach(Array(currentTarget.recipients.prefix(4).enumerated()), id: \.offset) { _, recipient in
                            pill(recipient, fg: palette.inkPrimary, bg: palette.surfaceSubtle)
                        }
                        if currentTarget.recipients.count > 4 {
                            pill(sf("contacts_ai.outreach.more_recipients", Int64(currentTarget.recipients.count - 4)), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                        }
                    }
                    if currentTarget.defaultRole != .to {
                        pill(sf("contacts_ai.outreach.role_badge", currentTarget.defaultRole.rawValue.uppercased()), fg: palette.accentAi, bg: palette.accentAiSoft)
                    }
                }
            }
            Spacer(minLength: 6)
            targetSwitcherMenu
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, 8)
        .background(palette.canvasList.opacity(0.65))
    }

    private var targetSwitcherMenu: some View {
        Menu {
            if !availableContacts.isEmpty {
                Section(s("contacts_ai.outreach.section_contacts")) {
                    ForEach(availableContacts.prefix(10)) { rec in
                        Button { selectContactTarget(rec) } label: {
                            Text(rec.displayName.isEmpty ? rec.email : "\(rec.displayName) (\(rec.email))")
                        }
                    }
                }
            }
            let orgDomains = domainGroups.filter { !$0.isPersonalWebmail }
            if !orgDomains.isEmpty {
                Section(s("contacts_ai.outreach.section_domains")) {
                    ForEach(orgDomains.prefix(6)) { dom in
                        Button { selectDomainTarget(dom) } label: { Text("@\(dom.domain) (\(dom.members.count))") }
                    }
                }
            }
            if !customGroups.isEmpty {
                Section(s("contacts_ai.outreach.section_groups")) {
                    ForEach(customGroups.prefix(6)) { grp in
                        Button { selectGroupTarget(grp) } label: { Text("\(grp.name) (\(grp.handleTag))") }
                    }
                }
            }
        } label: {
            Label(s("contacts_ai.outreach.switch_target"), systemImage: "person.2.crop.square.stack")
                .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary)
                .padding(.horizontal, 8).padding(.vertical, 4)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
    }

    private var controlsBar: some View {
        let glossaryCount = TranslationGlossaryStore.shared.enabledCount
        return HStack(spacing: PlumeMetrics.space2 + 2) {
            HStack(spacing: 5) {
                Text(s("contacts_ai.outreach.scenario_label")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkSecondary)
                Picker("", selection: $scenario) {
                    ForEach(ContactsAiOutreachScenario.allCases) { item in Text(item.localizedTitle(localeCode: localeCode)).tag(item) }
                }.labelsHidden().controlSize(.small).frame(width: 138)
            }
            HStack(spacing: 5) {
                Text(s("contacts_ai.outreach.tone_label")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkSecondary)
                Picker("", selection: $tone) {
                    ForEach(ContactsAiOutreachTone.allCases) { item in Text(item.localizedTitle(localeCode: localeCode)).tag(item) }
                }.labelsHidden().controlSize(.small).frame(width: 132)
            }
            HStack(spacing: 5) {
                Text(s("contacts_ai.outreach.lang_label")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkSecondary)
                Picker("", selection: $targetLanguage) {
                    ForEach(TranslationTargetLanguage.allCases) { lang in Text(lang.nativeName).tag(lang) }
                }.labelsHidden().controlSize(.small).frame(width: 120)
            }
            Spacer(minLength: 4)
            if glossaryCount > 0 {
                pill(sf("contacts_ai.outreach.glossary_badge", Int64(glossaryCount)), fg: palette.accentAi, bg: palette.accentAiSoft)
            }
            if !store.settings.ai.enabled && !isDemoActive {
                Button(s("contacts_ai.drawer.open_settings"), action: onOpenAiSettings)
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true)).fixedSize()
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, 8)
        .background(palette.surfaceCard.opacity(0.65))
    }

    private var talkingPointsBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            VStack(alignment: .leading, spacing: 4) {
                Text(s("contacts_ai.outreach.talking_points_label")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkSecondary)
                TextField(s("contacts_ai.outreach.talking_points_placeholder"), text: $talkingPoints)
                    .textFieldStyle(.roundedBorder).font(.system(size: 12))
            }
            Button { triggerGeneration(forceRefresh: true) } label: {
                Label(s(draft == nil ? "contacts_ai.outreach.generate" : "contacts_ai.outreach.regenerate"), systemImage: "sparkles")
                    .lineLimit(1).fixedSize(horizontal: true, vertical: false)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .disabled(isGenerating)
            .padding(.top, 16)
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, 8)
        .background(palette.surfaceSubtle.opacity(0.45))
    }

    // MARK: - Main Content

    @ViewBuilder
    private var mainContent: some View {
        if isGenerating {
            VStack(spacing: PlumeMetrics.space2) {
                ProgressView().controlSize(.regular)
                Text(s("contacts_ai.outreach.generating")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let errorMessage {
            VStack(spacing: PlumeMetrics.space2) {
                Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 22, weight: .semibold)).foregroundStyle(palette.accentDanger)
                Text(errorMessage).plumeFont(PlumeTypography.caption).foregroundStyle(palette.accentDanger).multilineTextAlignment(.center).frame(maxWidth: 460)
                Button(s("contacts_ai.outreach.regenerate")) { triggerGeneration(forceRefresh: true) }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let activeDraft = draft {
            loadedDraftContent(activeDraft)
        } else {
            VStack(spacing: PlumeMetrics.space2) {
                Image(systemName: "sparkles").font(.system(size: 22)).foregroundStyle(palette.accentAi)
                Text(s("contacts_ai.outreach.generating")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func loadedDraftContent(_ activeDraft: ContactsAiOutreachDraft) -> some View {
        let liveGuard = ContactsAiStrategistEngine.verifyOutreachFacts(
            target: currentTarget, talkingPoints: talkingPoints, subject: activeDraft.subject, body: activeDraft.body
        )
        return VStack(spacing: 0) {
            if !store.settings.ai.enabled && !isDemoActive {
                HStack(spacing: 6) {
                    Image(systemName: "info.circle.fill").font(.system(size: 11)).foregroundStyle(palette.accentAi)
                    Text(s("contacts_ai.outreach.ai_disabled_banner")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                    Spacer()
                }
                .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, 5)
                .background(palette.accentAiSoft.opacity(0.45))
                Divider().overlay(palette.borderSubtle)
            }

            HStack(spacing: 0) {
                targetDraftEditorPane(activeDraft).frame(maxWidth: .infinity, maxHeight: .infinity)
                Divider().overlay(palette.borderSubtle)
                backTranslationPane(activeDraft).frame(width: 320).frame(maxHeight: .infinity).background(palette.canvasList.opacity(0.55))
            }
            Divider().overlay(palette.borderSubtle)
            factGuardBar(liveGuard)
        }
    }

    private func targetDraftEditorPane(_ activeDraft: ContactsAiOutreachDraft) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Text(sf("contacts_ai.outreach.draft_pane", activeDraft.targetLanguage.nativeName))
                        .plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                    if activeDraft.isDemo {
                        pill(s("contacts_ai.drawer.badge.demo"), fg: palette.accentWarning, bg: palette.accentWarningSoft)
                    } else if activeDraft.fromCache {
                        pill(s("contacts_ai.drawer.badge.cached"), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                    } else if activeDraft.isHeuristic {
                        pill(s("contacts_ai.drawer.badge.heuristic"), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
                    } else {
                        pill(s("contacts_ai.drawer.badge.live"), fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
                    }
                    Spacer()
                    Button { copyTargetDraft(activeDraft) } label: {
                        Label(s("contacts_ai.outreach.copy_target"), systemImage: "doc.on.doc")
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                }

                Text(s("contacts_ai.outreach.field_subject")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkSecondary)
                TextField("", text: Binding(get: { draft?.subject ?? "" }, set: { draft?.subject = $0 }))
                    .textFieldStyle(.roundedBorder).font(.system(size: 12, weight: .medium))

                Text(s("contacts_ai.outreach.field_body")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkSecondary)
                TextEditor(text: Binding(get: { draft?.body ?? "" }, set: { draft?.body = $0 }))
                    .font(.system(size: 12)).scrollContentBackground(.hidden).padding(7)
                    .frame(minHeight: 190, maxHeight: 245)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
            .padding(PlumeMetrics.space3 + 2)
        }
    }

    private func backTranslationPane(_ activeDraft: ContactsAiOutreachDraft) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 5) {
                    Image(systemName: "character.bubble").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(palette.accentAi)
                    Text(sf("contacts_ai.outreach.back_pane", nativeLanguage.nativeName))
                        .plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                }

                VStack(alignment: .leading, spacing: 6) {
                    if !activeDraft.backTranslationSubject.isEmpty {
                        Text(activeDraft.backTranslationSubject).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary).textSelection(.enabled)
                    }
                    Text(activeDraft.backTranslationBody).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                }
                .padding(10).frame(maxWidth: .infinity, alignment: .leading)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 0.75))

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 5) {
                        Image(systemName: "sparkles").font(.system(size: 10.5, weight: .semibold)).foregroundStyle(palette.accentPrimary)
                        Text(s("contacts_ai.outreach.etiquette_title")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                    }
                    Text(activeDraft.etiquetteNote).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
                }
                .padding(9).frame(maxWidth: .infinity, alignment: .leading)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft.opacity(0.45)))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.accentAi.opacity(0.22), lineWidth: 0.75))
            }
            .padding(PlumeMetrics.space3 + 2)
        }
    }

    private func factGuardBar(_ guardReport: ContactsAiFactGuardReport) -> some View {
        let total = guardReport.preservedTokens.count + guardReport.missingTokens.count
        let tint = guardReport.isClean ? palette.accentSuccess : palette.accentWarning
        let statusText: String = total == 0 ? s("contacts_ai.outreach.guard_none")
            : (guardReport.isClean ? sf("contacts_ai.outreach.guard_clean", Int64(guardReport.preservedTokens.count))
               : sf("contacts_ai.outreach.guard_missing", Int64(guardReport.missingTokens.count)))

        return HStack(spacing: 8) {
            Image(systemName: guardReport.isClean ? "checkmark.shield.fill" : "exclamationmark.triangle.fill").font(.system(size: 12, weight: .semibold)).foregroundStyle(tint)
            Text(s("contacts_ai.outreach.guard_title")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
            Text(statusText).plumeFont(PlumeTypography.timestamp).foregroundStyle(tint).lineLimit(1)

            if !guardReport.missingTokens.isEmpty {
                PlumeFlowLayout(horizontalSpacing: 4, verticalSpacing: 4) {
                    ForEach(guardReport.missingTokens, id: \.self) { token in
                        Text(token).font(.system(size: 10, design: .monospaced)).foregroundStyle(palette.accentWarning)
                            .padding(.horizontal, 5).padding(.vertical, 1.5).background(Capsule().fill(palette.accentWarningSoft))
                    }
                }
            }
            Spacer(minLength: 4)
            if !guardReport.missingTokens.isEmpty {
                Button(s("contacts_ai.outreach.guard_reinsert")) { reinsertMissingFacts(guardReport.missingTokens) }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, 7).background(palette.surfaceSubtle.opacity(0.65))
    }

    private var footerBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Spacer(minLength: 4)
            Button { if let activeDraft = draft { copyBilingualDraft(activeDraft) } } label: {
                Label(s("contacts_ai.outreach.copy_bilingual"), systemImage: "doc.on.doc").lineLimit(1).fixedSize(horizontal: true, vertical: false)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(draft == nil || isGenerating)

            Button { if let activeDraft = draft { openInCompose(activeDraft) } } label: {
                Label(s("contacts_ai.outreach.open_compose"), systemImage: "paperplane.fill").lineLimit(1).fixedSize(horizontal: true, vertical: false)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .disabled(draft == nil || isGenerating)
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space2 + 2).background(palette.surfaceCard)
    }

    // MARK: - Generation & Actions

    private func triggerGeneration(forceRefresh: Bool) {
        generationTask?.cancel()
        generationTask = Task { @MainActor in await runGeneration(forceRefresh: forceRefresh) }
    }

    @MainActor
    private func runGeneration(forceRefresh: Bool) async {
        errorMessage = nil
        let target = currentTarget
        let activeScenario = scenario
        let activeTone = tone
        let lang = targetLanguage
        let points = talkingPoints

        let glossary = ContactsAiStrategistEngine.activeGlossaryEntries(
            matching: [target.title, target.domainHint ?? "", points], isDemo: isDemoActive, localeCode: localeCode
        )
        let cacheKey = ContactsAiStrategistEngine.outreachCacheKey(
            target: target, scenario: activeScenario, tone: activeTone, targetLanguage: lang,
            talkingPoints: points, uiLocaleCode: localeCode, glossaryFingerprint: glossary.fingerprint
        )

        if !forceRefresh, !isDemoActive,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           var cached = ContactsAiStrategistEngine.decodeCache(
               cachedJson, as: ContactsAiOutreachDraft.self, skipDemoEntries: true, isDemoPredicate: { $0.isDemo || $0.isHeuristic }
           ) {
            cached.fromCache = true
            draft = cached
            return
        }

        if isDemoActive {
            draft = ContactsAiStrategistEngine.demoOutreachDraft(
                target: target, scenario: activeScenario, tone: activeTone, targetLanguage: lang,
                talkingPoints: points, uiLocaleCode: localeCode, markAsDemo: true, isHeuristic: false
            )
            return
        }

        if !store.settings.ai.enabled {
            draft = ContactsAiStrategistEngine.demoOutreachDraft(
                target: target, scenario: activeScenario, tone: activeTone, targetLanguage: lang,
                talkingPoints: points, uiLocaleCode: localeCode, markAsDemo: false, isHeuristic: true
            )
            return
        }

        isGenerating = true
        defer { isGenerating = false }

        let prompt = ContactsAiStrategistEngine.buildOutreachPrompt(
            target: target, scenario: activeScenario, tone: activeTone, targetLanguage: lang,
            talkingPoints: points, uiLocaleCode: localeCode, glossaryEntries: glossary.entries
        )

        do {
            let generated: ContactsAiOutreachDraft
            if let anchorId = resolveAnchorMessageId(for: target) {
                let res = try await store.client.aiDraftReply(messageId: anchorId, instruction: prompt, outputLanguage: lang.aiLanguageCode)
                guard !Task.isCancelled else { return }
                generated = ContactsAiStrategistEngine.parseOutreachResponse(
                    rawText: res.body, target: target, scenario: activeScenario, tone: activeTone,
                    targetLanguage: lang, talkingPoints: points, uiLocaleCode: localeCode
                )
            } else {
                generated = try await generateViaTranslationFallback(
                    target: target, scenario: activeScenario, tone: activeTone, targetLanguage: lang, talkingPoints: points
                )
                guard !Task.isCancelled else { return }
            }

            draft = generated
            if !generated.isDemo && !generated.isHeuristic, let encoded = ContactsAiStrategistEngine.encodeCache(generated) {
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
        } catch {
            guard !Task.isCancelled else { return }
            errorMessage = ContactsAiStrategistL10n.format("contacts_ai.error.outreach_failed", localeCode: localeCode, error.localizedDescription)
        }
    }

    private func generateViaTranslationFallback(
        target: ContactsAiOutreachTarget, scenario: ContactsAiOutreachScenario, tone: ContactsAiOutreachTone,
        targetLanguage: TranslationTargetLanguage, talkingPoints: String
    ) async throws -> ContactsAiOutreachDraft {
        let seed = ContactsAiStrategistEngine.demoOutreachDraft(
            target: target, scenario: scenario, tone: tone, targetLanguage: targetLanguage,
            talkingPoints: talkingPoints, uiLocaleCode: localeCode, markAsDemo: false, isHeuristic: false
        )
        let tr = try await store.client.aiTranslateText(subject: seed.subject, body: seed.body, targetLanguage: targetLanguage.aiLanguageCode)
        let finalSubject = tr.translatedSubject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? seed.subject : tr.translatedSubject
        let finalBody = tr.translatedBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? seed.body : tr.translatedBody

        var backSubj = seed.backTranslationSubject
        var backBody = seed.backTranslationBody
        if targetLanguage != nativeLanguage,
           let back = try? await store.client.aiTranslateText(subject: finalSubject, body: finalBody, targetLanguage: nativeLanguage.aiLanguageCode) {
            if !back.translatedSubject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { backSubj = back.translatedSubject }
            if !back.translatedBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { backBody = back.translatedBody }
        }

        let guardReport = ContactsAiStrategistEngine.verifyOutreachFacts(target: target, talkingPoints: talkingPoints, subject: finalSubject, body: finalBody)
        return ContactsAiOutreachDraft(
            targetLanguage: targetLanguage, scenario: scenario, tone: tone, subject: finalSubject, body: finalBody,
            backTranslationSubject: backSubj, backTranslationBody: backBody, etiquetteNote: seed.etiquetteNote,
            factGuard: guardReport, isDemo: false, isHeuristic: false, fromCache: false
        )
    }

    private func resolveAnchorMessageId(for target: ContactsAiOutreachTarget) -> String? {
        let emails = Set(target.recipients.map(ContactsDirectoryBuilder.normalizeEmail))
        if let matched = store.messages.first(where: { emails.contains(ContactsDirectoryBuilder.normalizeEmail($0.from.address)) }) {
            return matched.id
        }
        return store.messages.first?.id
    }

    private func selectContactTarget(_ rec: DirectoryContactRecord) {
        let inferred = ContactsAiStrategistEngine.inferLanguage(email: rec.email, displayName: rec.displayName, domain: rec.domain)
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            currentTarget = ContactsAiOutreachTarget(
                id: "contact:\(rec.email)", title: rec.effectiveTitle, recipients: [rec.formattedRecipient],
                domainHint: rec.domain.isEmpty ? nil : rec.domain, suggestedLanguage: inferred, isGroup: false, defaultRole: .to
            )
            targetLanguage = inferred
            if scenario == .groupAnnouncement { scenario = .warmCheckIn }
        }
    }

    private func selectDomainTarget(_ dom: ContactDomainGroup) {
        let label = ContactsAiStrategistEngine.organizationName(from: dom.domain)
        let inferred = ContactsAiStrategistEngine.inferLanguage(email: dom.members.first?.email ?? "", displayName: label, domain: dom.domain)
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            currentTarget = ContactsAiOutreachTarget(
                id: "domain:\(dom.domain)", title: label, recipients: dom.members.map(\.formattedRecipient),
                domainHint: dom.domain, suggestedLanguage: inferred, isGroup: true, defaultRole: .to
            )
            targetLanguage = inferred
            scenario = .groupAnnouncement
        }
    }

    private func selectGroupTarget(_ grp: ContactGroupRecord) {
        let firstDomain = grp.members.first.map { ContactsDiscoveryEngine.extractDomain(from: ContactsDirectoryBuilder.normalizeEmail($0)) } ?? ""
        let inferred = ContactsAiStrategistEngine.inferLanguage(email: grp.members.first ?? "", displayName: grp.name, domain: firstDomain)
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            currentTarget = ContactsAiOutreachTarget(
                id: "group:\(grp.id.uuidString)", title: grp.name, recipients: grp.members,
                domainHint: firstDomain.isEmpty ? nil : firstDomain, suggestedLanguage: inferred, isGroup: true, defaultRole: grp.defaultRole
            )
            targetLanguage = inferred
            scenario = .groupAnnouncement
        }
    }

    private func reinsertMissingFacts(_ missing: [String]) {
        guard var active = draft, !missing.isEmpty else { return }
        active.body = active.body.trimmingCharacters(in: .whitespacesAndNewlines) + "\n\n" + missing.joined(separator: " · ")
        active.factGuard = ContactsAiStrategistEngine.verifyOutreachFacts(target: currentTarget, talkingPoints: talkingPoints, subject: active.subject, body: active.body)
        draft = active
        store.showActionToast(s("contacts_ai.toast.facts_reinserted"))
    }

    private func copyTargetDraft(_ activeDraft: ContactsAiOutreachDraft) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString("\(activeDraft.subject)\n\n\(activeDraft.body)", forType: .string)
        store.showActionToast(s("contacts_ai.toast.draft_copied"))
    }

    private func copyBilingualDraft(_ activeDraft: ContactsAiOutreachDraft) {
        let text = "\(activeDraft.subject)\n\n\(activeDraft.body)\n\n--- \(nativeLanguage.nativeName) ---\n\(activeDraft.backTranslationSubject)\n\n\(activeDraft.backTranslationBody)"
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        store.showActionToast(s("contacts_ai.toast.bilingual_copied"))
    }

    private func openInCompose(_ activeDraft: ContactsAiOutreachDraft) {
        store.prepareNewCompose()
        let joined = currentTarget.formattedRecipientsLine
        switch currentTarget.defaultRole {
        case .to: store.composeState.to = joined
        case .cc: store.composeState.cc = joined
        case .bcc: store.composeState.bcc = joined
        }
        store.composeState.subject = activeDraft.subject
        store.composeState.body = activeDraft.body
        store.composeState.suggestedTranslateLanguage = activeDraft.targetLanguage
        openWindow(id: "compose")
        store.showActionToast(s("contacts_ai.toast.opened_compose"))
        dismiss()
    }

    private func pill(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text).font(.system(size: 10, weight: .semibold)).foregroundStyle(fg)
            .padding(.horizontal, 7).padding(.vertical, 2.5).background(Capsule().fill(bg))
            .lineLimit(1).fixedSize(horizontal: true, vertical: false)
    }
}
