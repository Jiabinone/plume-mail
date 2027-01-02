import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeProductivityKit
import SwiftUI

/// Live AI Responses API orchestration, 6-hour SQLite KV caching, batch save/VIP promotion,
/// back-translated warm-intro composer, and Compose handoff for `ContactsDiscoverySectionView`.
extension ContactsDiscoverySectionView {
    var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode
    }

    var aiQualifierToggleButton: some View {
        Button { toggleAiDrawer() } label: {
            Label(
                ContactsDiscoveryAiL10n.string("disc_ai.trigger.button", localeCode: localeCode),
                systemImage: "sparkles"
            )
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
        }
        .buttonStyle(SettingsActionButtonStyle(variant: showAiDrawer ? .primary : .secondary, compact: true))
        .help(ContactsDiscoveryAiL10n.string("disc_ai.trigger.help", localeCode: localeCode))
    }

    var aiQualifierDrawerSlot: some View {
        ContactsDiscoveryAiDrawerView(
            mode: mode,
            report: aiReport,
            isLoading: aiIsQualifying,
            errorMessage: aiErrorMessage,
            isAiEnabled: store.settings.ai.enabled,
            isDemoActive: isDemoActive,
            localeCode: localeCode,
            onRefresh: { triggerAiQualification(forceRefresh: true) },
            onCollapse: {
                PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
                    showAiDrawer = false
                }
            },
            onSaveAllRecommended: {
                applyRecommendedSaves(includeStandardSaves: true)
            },
            onPromoteVipsOnly: {
                applyRecommendedSaves(includeStandardSaves: false)
            },
            onOpenStudio: { tab, recipientEmail, domain in
                openAiStudio(tab: tab, recipientEmail: recipientEmail, domain: domain)
            }
        )
    }

    var aiQualifierStudioSheet: some View {
        ContactsDiscoveryAiStudioSheetView(
            store: store,
            contactStore: contactStore,
            candidates: candidates,
            domainGroups: domainGroups,
            report: aiReport,
            isQualifying: aiIsQualifying,
            isDemoActive: isDemoActive,
            initialTab: aiStudioInitialTab,
            initialRecipientEmail: aiStudioInitialRecipientEmail,
            initialDomain: aiStudioInitialDomain,
            onRefreshQualification: { triggerAiQualification(forceRefresh: true) },
            onSaveVerdict: { verdict, promoteToVip in
                saveVerdictCandidate(verdict, promoteToVip: promoteToVip)
            },
            onApplyRecommended: { includeStandardSaves in
                applyRecommendedSaves(includeStandardSaves: includeStandardSaves)
            },
            onPromoteDomainVip: { domain in
                promoteDomainGroupByName(domain)
            },
            onGenerateWarmIntro: { email, name, domain, domainBrief, intent, tone, targetLang, note, forceRefresh in
                await generateWarmIntro(
                    recipientEmail: email,
                    recipientName: name,
                    domain: domain,
                    domainBrief: domainBrief,
                    intent: intent,
                    tone: tone,
                    targetLanguage: targetLang,
                    note: note,
                    forceRefresh: forceRefresh
                )
            },
            onOpenInCompose: { draft in
                openWarmIntroInCompose(draft)
            }
        )
    }

    // MARK: - Drawer & Studio Lifecycle

    func toggleAiDrawer() {
        PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
            showAiDrawer.toggle()
        }
        if showAiDrawer && aiReport == nil && !aiIsQualifying {
            triggerAiQualification(forceRefresh: false)
        }
    }

    func openAiStudio(
        tab: DiscoveryAiStudioTab,
        recipientEmail: String?,
        domain: String?
    ) {
        aiStudioInitialTab = tab
        aiStudioInitialRecipientEmail = recipientEmail
        aiStudioInitialDomain = domain
        if aiReport == nil && !aiIsQualifying {
            triggerAiQualification(forceRefresh: false)
        }
        showAiStudio = true
    }

    func triggerAiQualification(forceRefresh: Bool) {
        aiQualifyTask?.cancel()
        aiQualifyTask = Task { @MainActor in
            await runAiQualification(forceRefresh: forceRefresh)
        }
    }

    @MainActor
    func runAiQualification(forceRefresh: Bool) async {
        aiErrorMessage = nil
        let activeCandidates = candidates
        let activeDomains = domainGroups
        let outputLang = TranslationTargetLanguage.from(code: localeCode)

        let glossaryTexts = activeCandidates.prefix(12).map { "\($0.displayName) \($0.domain)" }
            + activeDomains.prefix(8).map(\.domain)
        let glossary = ContactsDiscoveryAiEngine.activeGlossaryEntries(
            matching: glossaryTexts,
            isDemo: isDemoActive,
            localeCode: localeCode
        )
        let cacheKey = ContactsDiscoveryAiEngine.cacheKey(
            candidates: activeCandidates,
            domainGroups: activeDomains,
            localeCode: localeCode,
            glossaryFingerprint: glossary.fingerprint
        )

        if !forceRefresh,
           !isDemoActive,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           var cached = ContactsDiscoveryAiEngine.decodeCache(
               cachedJson,
               as: ContactsDiscoveryAiReport.self,
               skipDemoEntries: true,
               isDemoPredicate: { $0.isDemo || $0.isHeuristic }
           ) {
            cached.fromCache = true
            aiReport = ContactsDiscoveryAiEngine.verifyFacts(
                report: cached,
                candidates: activeCandidates,
                domainGroups: activeDomains
            )
            return
        }

        if isDemoActive {
            aiReport = ContactsDiscoveryAiEngine.demoReport(
                candidates: activeCandidates,
                domainGroups: activeDomains,
                localeCode: localeCode
            )
            return
        }

        if !store.settings.ai.enabled {
            aiReport = ContactsDiscoveryAiEngine.qualifyLocally(
                candidates: activeCandidates,
                domainGroups: activeDomains,
                localeCode: localeCode,
                isDemo: false
            )
            return
        }

        aiIsQualifying = true
        defer { aiIsQualifying = false }

        let prompt = ContactsDiscoveryAiEngine.buildQualifierPrompt(
            candidates: activeCandidates,
            domainGroups: activeDomains,
            outputLanguage: outputLang,
            uiLocaleCode: localeCode,
            glossaryEntries: glossary.entries
        )

        do {
            let res = try await store.client.aiCompleteText(
                system: "Contacts Discovery Bilingual Qualifier",
                prompt: prompt,
                scenario: "analysis",
                outputLanguage: outputLang.aiLanguageCode,
                responseFormat: "json",
                glossary: TranslationGlossaryStore.shared.rpcGlossaryParams
            )
            guard !Task.isCancelled else { return }

            let parsed = ContactsDiscoveryAiEngine.parseQualifierResponse(
                rawText: res.text,
                candidates: activeCandidates,
                domainGroups: activeDomains,
                outputLanguage: outputLang,
                localeCode: localeCode
            )
            aiReport = parsed

            if !parsed.isDemo && !parsed.isHeuristic,
               let encoded = ContactsDiscoveryAiEngine.encodeCache(parsed) {
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
        } catch {
            guard !Task.isCancelled else { return }
            aiReport = ContactsDiscoveryAiEngine.qualifyLocally(
                candidates: activeCandidates,
                domainGroups: activeDomains,
                localeCode: localeCode,
                isDemo: false
            )
            aiErrorMessage = ContactsDiscoveryAiL10n.format(
                "disc_ai.error.qualify_failed",
                localeCode: localeCode,
                error.localizedDescription
            )
        }
    }

    // MARK: - Save & VIP Promotion Actions

    func saveVerdictCandidate(_ verdict: DiscoveryAiCandidateVerdict, promoteToVip: Bool) {
        if let matched = candidates.first(where: { $0.email == verdict.email }) {
            saveCandidate(matched, promoteToVip: promoteToVip)
            return
        }
        let synthetic = FrequentSenderCandidate(
            email: verdict.email,
            displayName: verdict.displayName,
            domain: verdict.domain,
            messageCount: 1,
            unreadCount: 0,
            lastSeenTs: Int64(Date().timeIntervalSince1970),
            isVip: false
        )
        saveCandidate(synthetic, promoteToVip: promoteToVip)
    }

    func applyRecommendedSaves(includeStandardSaves: Bool) {
        let report = aiReport ?? ContactsDiscoveryAiEngine.qualifyLocally(
            candidates: candidates,
            domainGroups: domainGroups,
            localeCode: localeCode,
            isDemo: isDemoActive
        )
        let targetVerdicts = includeStandardSaves ? report.recommendedSaveVerdicts : report.vipRecommendedVerdicts
        guard !targetVerdicts.isEmpty else {
            onFeedback(ContactsDiscoveryAiL10n.string("disc_ai.feedback.nothing_to_apply", localeCode: localeCode), false)
            return
        }

        let candByEmail = Dictionary(uniqueKeysWithValues: candidates.map { ($0.email, $0) })
        let nowTs = Int64(Date().timeIntervalSince1970)
        var savedCount = 0
        var vipPayloads: [(address: String, displayName: String?)] = []

        for verdict in targetVerdicts {
            let source = candByEmail[verdict.email]
            let alreadySaved = contactStore.suggestion(for: verdict.email) != nil
            let shouldVip = verdict.tier == .promoteVip && !(source?.isVip ?? false)

            if !alreadySaved {
                let effectiveTs = max(source?.lastSeenTs ?? 0, nowTs)
                _ = contactStore.upsertManualContact(
                    email: verdict.email,
                    displayName: source?.displayName ?? verdict.displayName,
                    isPinned: false,
                    now: effectiveTs
                )
                savedCount += 1
            }

            if shouldVip {
                let cleanName = (source?.displayName ?? verdict.displayName).trimmingCharacters(in: .whitespacesAndNewlines)
                vipPayloads.append((address: verdict.email, displayName: cleanName.isEmpty ? nil : cleanName))
            }
        }

        if savedCount == 0 && vipPayloads.isEmpty {
            onFeedback(ContactsDiscoveryAiL10n.string("disc_ai.feedback.nothing_to_apply", localeCode: localeCode), false)
            return
        }

        if savedCount > 0 {
            onContactsChanged()
        }

        if includeStandardSaves {
            onFeedback(
                ContactsDiscoveryAiL10n.format(
                    "disc_ai.feedback.saved_batch",
                    localeCode: localeCode,
                    Int64(max(savedCount, vipPayloads.count)),
                    Int64(vipPayloads.count)
                ),
                false
            )
        } else {
            onFeedback(
                ContactsDiscoveryAiL10n.format(
                    "disc_ai.feedback.vips_batch",
                    localeCode: localeCode,
                    Int64(vipPayloads.count)
                ),
                false
            )
        }

        if !vipPayloads.isEmpty {
            Task {
                await store.setSendersVip(vipPayloads, isVip: true)
            }
        }
    }

    func promoteDomainGroupByName(_ domain: String) {
        let normDomain = domain.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard let group = domainGroups.first(where: { $0.domain == normDomain }) else { return }
        promoteDomainGroupToVip(group)
    }

    // MARK: - Warm-Intro Composer & Compose Handoff

    @MainActor
    func generateWarmIntro(
        recipientEmail: String,
        recipientName: String,
        domain: String,
        domainBrief: DiscoveryAiDomainBrief?,
        intent: DiscoveryAiWarmIntroIntent,
        tone: DiscoveryAiTone,
        targetLanguage: TranslationTargetLanguage,
        note: String,
        forceRefresh: Bool
    ) async -> Result<DiscoveryAiWarmIntroDraft, Error> {
        let glossary = ContactsDiscoveryAiEngine.activeGlossaryEntries(
            matching: [recipientName, domain, note],
            isDemo: isDemoActive,
            localeCode: localeCode
        )
        let cacheKey = ContactsDiscoveryAiEngine.warmIntroCacheKey(
            recipientEmail: recipientEmail,
            recipientName: recipientName,
            domain: domain,
            intent: intent,
            tone: tone,
            targetLanguage: targetLanguage,
            note: note,
            uiLocaleCode: localeCode,
            glossaryFingerprint: glossary.fingerprint
        )

        if !forceRefresh,
           !isDemoActive,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           var cached = ContactsDiscoveryAiEngine.decodeCache(
               cachedJson,
               as: DiscoveryAiWarmIntroDraft.self,
               skipDemoEntries: true,
               isDemoPredicate: { $0.isDemo || $0.isHeuristic }
           ) {
            cached.fromCache = true
            return .success(cached)
        }

        if isDemoActive {
            return .success(
                ContactsDiscoveryAiEngine.demoWarmIntroDraft(
                    recipientEmail: recipientEmail,
                    recipientName: recipientName,
                    domain: domain,
                    intent: intent,
                    tone: tone,
                    targetLanguage: targetLanguage,
                    note: note,
                    uiLocaleCode: localeCode,
                    markAsDemo: true,
                    isHeuristic: false
                )
            )
        }

        if !store.settings.ai.enabled {
            return .success(
                ContactsDiscoveryAiEngine.demoWarmIntroDraft(
                    recipientEmail: recipientEmail,
                    recipientName: recipientName,
                    domain: domain,
                    intent: intent,
                    tone: tone,
                    targetLanguage: targetLanguage,
                    note: note,
                    uiLocaleCode: localeCode,
                    markAsDemo: false,
                    isHeuristic: true
                )
            )
        }

        let prompt = ContactsDiscoveryAiEngine.buildWarmIntroPrompt(
            recipientName: recipientName,
            recipientEmail: recipientEmail,
            domainBrief: domainBrief,
            intent: intent,
            tone: tone,
            targetLanguage: targetLanguage,
            note: note,
            glossary: glossary.entries,
            uiLocaleCode: localeCode
        )

        do {
            let res = try await store.client.aiCompleteText(
                system: "Cross-Border Warm Intro Composer",
                prompt: prompt,
                scenario: "compose",
                outputLanguage: targetLanguage.aiLanguageCode,
                responseFormat: "json",
                glossary: TranslationGlossaryStore.shared.rpcGlossaryParams
            )
            var parsed = ContactsDiscoveryAiEngine.parseWarmIntroResponse(
                rawText: res.text,
                recipientEmail: recipientEmail,
                recipientName: recipientName,
                domain: domain,
                intent: intent,
                tone: tone,
                targetLanguage: targetLanguage,
                note: note,
                uiLocaleCode: localeCode
            )

            // Perform explicit literal back-translation into UI locale for verification fidelity
            let uiLang = TranslationTargetLanguage.from(code: localeCode)
            if targetLanguage != uiLang,
               let back = try? await store.client.aiTranslateText(
                   subject: parsed.subject,
                   body: parsed.body,
                   targetLanguage: uiLang.aiLanguageCode,
                   tone: "literal",
                   glossary: TranslationGlossaryStore.shared.rpcGlossaryParams
               ) {
                let backSubj = back.translatedSubject.trimmingCharacters(in: .whitespacesAndNewlines)
                let backBody = back.translatedBody.trimmingCharacters(in: .whitespacesAndNewlines)
                if !backSubj.isEmpty { parsed.backTranslatedSubject = backSubj }
                if !backBody.isEmpty { parsed.backTranslatedBody = backBody }
            }

            if let encoded = ContactsDiscoveryAiEngine.encodeCache(parsed) {
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
            return .success(parsed)
        } catch {
            return .failure(error)
        }
    }

    func openWarmIntroInCompose(_ draft: DiscoveryAiWarmIntroDraft) {
        let formattedTo: String
        if draft.recipientEmail.isEmpty {
            formattedTo = ""
        } else {
            formattedTo = ContactSuggestion(
                email: draft.recipientEmail,
                displayName: draft.recipientName,
                interactionCount: 1,
                lastUsedTs: 0,
                isPinned: false,
                source: .mailbox
            ).formattedRecipient
        }

        store.prepareNewCompose()
        store.composeState.to = formattedTo
        store.composeState.subject = draft.subject
        store.composeState.body = draft.body
        store.composeState.suggestedTranslateLanguage = draft.targetLanguage
        openWindow(id: "compose")
        onFeedback(ContactsDiscoveryAiL10n.string("disc_ai.feedback.opened_compose", localeCode: localeCode), false)
    }
}
