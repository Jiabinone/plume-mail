import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeProductivityKit
import SwiftUI

/// AI Contacts & VIP Relationship Strategist orchestration:
/// SQLite KV caching (`contacts_ai_net:`), live Responses API execution, VIP promotion,
/// domain filter jump, Markdown brief copy, and Bilingual Outreach Studio sheet launch.
extension ContactsDirectorySheetView {
    var aiStrategistToggleButton: some View {
        Button { toggleAiDrawer() } label: {
            Label(
                ContactsAiStrategistL10n.string("contacts_ai.trigger.button", localeCode: localeCode),
                systemImage: "sparkles"
            )
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
        }
        .buttonStyle(SettingsActionButtonStyle(variant: showAiDrawer ? .primary : .secondary, compact: true))
        .help(ContactsAiStrategistL10n.string("contacts_ai.trigger.help", localeCode: localeCode))
    }

    var aiStrategistDrawerPane: some View {
        let records = allRecords
        let domains = domainGroups
        return ContactsAiStrategistDrawerView(
            activeTab: $aiDrawerTab,
            outputLanguage: $aiOutputLanguage,
            report: aiNetworkReport,
            vipEmailSet: vipEmailSet,
            totalContactsCount: records.count,
            vipCount: records.filter(\.isVip).count,
            orgClusterCount: domains.filter { !$0.isPersonalWebmail }.count,
            isLoading: aiIsAnalyzing,
            errorMessage: aiErrorMessage,
            isAiEnabled: store.settings.ai.enabled,
            isDemoActive: isDemoActive,
            localeCode: localeCode,
            onRefresh: { triggerAiNetworkAnalysis(forceRefresh: true) },
            onPromoteVip: { rec in promoteRecommendedVip(rec) },
            onFilterDomain: { domain in filterDirectoryByDomain(domain) },
            onOutreachForDomain: { domain, orgLabel in
                openOutreachForDomain(domain, organizationLabel: orgLabel)
            },
            onOutreachForContact: { profile in
                openOutreachForContact(
                    email: profile.email,
                    displayName: profile.displayName,
                    domain: profile.domain,
                    suggestedLanguage: profile.targetLanguage
                )
            },
            onOpenGeneralOutreach: { openGeneralOutreach() },
            onCopyBrief: { copyAiNetworkBriefMarkdown() },
            onOpenAiSettings: { openAiSettings() },
            onCollapse: {
                PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
                    showAiDrawer = false
                }
            }
        )
    }

    func aiOutreachSheetContent(_ target: ContactsAiOutreachTarget) -> some View {
        _ = groupsRevision
        return ContactsAiOutreachSheetView(
            store: store,
            initialTarget: target,
            availableContacts: allRecords,
            domainGroups: domainGroups,
            customGroups: groupStore.allGroups(),
            isDemoActive: isDemoActive,
            onOpenAiSettings: {
                aiOutreachTarget = nil
                openAiSettings()
            }
        )
    }

    func resolvedDefaultContactsAiLanguage() -> TranslationTargetLanguage {
        let configured = store.settings.ai.targetLanguage.trimmingCharacters(in: .whitespacesAndNewlines)
        if !configured.isEmpty && configured.lowercased() != "auto" {
            return configured.lowercased().hasPrefix("en") ? .en : TranslationTargetLanguage.from(code: configured)
        }
        return localeCode.lowercased().hasPrefix("en") ? .en : TranslationTargetLanguage.from(code: localeCode)
    }

    func toggleAiDrawer() {
        if !aiOutputLanguageInitialized {
            aiOutputLanguage = resolvedDefaultContactsAiLanguage()
            aiOutputLanguageInitialized = true
        }
        PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
            showAiDrawer.toggle()
        }
        if showAiDrawer && aiNetworkReport == nil && !aiIsAnalyzing {
            triggerAiNetworkAnalysis(forceRefresh: false)
        }
    }

    func triggerAiNetworkAnalysis(forceRefresh: Bool) {
        aiTask?.cancel()
        aiTask = Task { @MainActor in
            await runAiNetworkAnalysis(forceRefresh: forceRefresh)
        }
    }

    @MainActor
    func runAiNetworkAnalysis(forceRefresh: Bool) async {
        aiErrorMessage = nil
        let records = allRecords
        let candidates = discoverCandidates
        let domains = domainGroups
        let groups = groupStore.allGroups()
        let targetLang = aiOutputLanguage

        let glossaryTexts = records.prefix(12).map { "\($0.displayName) \($0.domain)" }
            + groups.prefix(6).map(\.name)
        let glossary = ContactsAiStrategistEngine.activeGlossaryEntries(
            matching: glossaryTexts,
            isDemo: isDemoActive,
            localeCode: localeCode
        )
        let cacheKey = ContactsAiStrategistEngine.networkCacheKey(
            records: records,
            candidates: candidates,
            domainGroups: domains,
            groups: groups,
            outputLanguage: targetLang,
            glossaryFingerprint: glossary.fingerprint
        )

        if !forceRefresh,
           !isDemoActive,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           var cached = ContactsAiStrategistEngine.decodeCache(
               cachedJson,
               as: ContactsAiNetworkReport.self,
               skipDemoEntries: true,
               isDemoPredicate: { $0.isDemo || $0.isHeuristic }
           ) {
            cached.fromCache = true
            aiNetworkReport = cached
            return
        }

        if isDemoActive {
            aiNetworkReport = ContactsAiStrategistEngine.demoNetworkReport(
                records: records,
                candidates: candidates,
                domainGroups: domains,
                groups: groups,
                outputLanguage: targetLang,
                localeCode: localeCode
            )
            return
        }

        if !store.settings.ai.enabled {
            aiNetworkReport = ContactsAiStrategistEngine.heuristicNetworkReport(
                records: records,
                candidates: candidates,
                domainGroups: domains,
                groups: groups,
                outputLanguage: targetLang,
                localeCode: localeCode
            )
            return
        }

        aiIsAnalyzing = true
        defer { aiIsAnalyzing = false }

        let digest = ContactsAiStrategistEngine.buildDirectoryDigest(
            records: records,
            candidates: candidates,
            domainGroups: domains,
            groups: groups
        )
        let prompt = ContactsAiStrategistEngine.buildNetworkAnalysisPrompt(
            digest: digest,
            outputLanguage: targetLang,
            uiLocaleCode: localeCode,
            glossaryEntries: glossary.entries
        )

        do {
            let report: ContactsAiNetworkReport
            if let anchorId = resolveNetworkAnchorMessageId(records: records, candidates: candidates) {
                let reply = try await store.client.aiDraftReply(
                    messageId: anchorId,
                    instruction: prompt,
                    outputLanguage: targetLang.aiLanguageCode
                )
                guard !Task.isCancelled else { return }
                report = ContactsAiStrategistEngine.parseNetworkResponse(
                    rawText: reply.body,
                    records: records,
                    candidates: candidates,
                    domainGroups: domains,
                    groups: groups,
                    outputLanguage: targetLang,
                    localeCode: localeCode
                )
            } else {
                let seed = ContactsAiStrategistEngine.heuristicNetworkReport(
                    records: records,
                    candidates: candidates,
                    domainGroups: domains,
                    groups: groups,
                    outputLanguage: targetLang,
                    localeCode: localeCode
                )
                let tr = try await store.client.aiTranslateText(
                    subject: "",
                    body: seed.executiveSummary,
                    targetLanguage: targetLang.aiLanguageCode
                )
                guard !Task.isCancelled else { return }
                let translatedSummary = tr.translatedBody.trimmingCharacters(in: .whitespacesAndNewlines)
                report = ContactsAiNetworkReport(
                    executiveSummary: translatedSummary.isEmpty ? seed.executiveSummary : translatedSummary,
                    vipRecommendations: seed.vipRecommendations,
                    orgClusters: seed.orgClusters,
                    languageProfiles: seed.languageProfiles,
                    outputLanguage: targetLang,
                    isDemo: false,
                    isHeuristic: false,
                    fromCache: false
                )
            }

            aiNetworkReport = report
            if !report.isDemo && !report.isHeuristic,
               let encoded = ContactsAiStrategistEngine.encodeCache(report) {
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
        } catch {
            guard !Task.isCancelled else { return }
            aiErrorMessage = ContactsAiStrategistL10n.format(
                "contacts_ai.error.analysis_failed",
                localeCode: localeCode,
                error.localizedDescription
            )
        }
    }

    private func resolveNetworkAnchorMessageId(
        records: [DirectoryContactRecord],
        candidates: [FrequentSenderCandidate]
    ) -> String? {
        let knownEmails = Set(records.map(\.email) + candidates.map(\.email))
        if let matched = store.messages.first(where: {
            knownEmails.contains(ContactsDirectoryBuilder.normalizeEmail($0.from.address))
        }) {
            return matched.id
        }
        return store.messages.first?.id
    }

    // MARK: - Actions

    func promoteRecommendedVip(_ rec: ContactsAiVipRecommendation) {
        let normEmail = ContactsDirectoryBuilder.normalizeEmail(rec.email)
        guard ContactsDirectoryBuilder.isValidContactEmail(normEmail) else { return }

        if contactStore.suggestion(for: normEmail) == nil {
            _ = contactStore.upsertManualContact(
                email: normEmail,
                displayName: rec.displayName,
                isPinned: false
            )
            contactsRevision += 1
        }

        if !store.isSenderVip(address: normEmail) {
            let trimmedName = rec.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
            Task {
                await store.toggleSenderVip(
                    senderAddr: normEmail,
                    displayName: trimmedName.isEmpty ? nil : trimmedName
                )
            }
        }

        feedbackMessage = ContactsAiStrategistL10n.format(
            "contacts_ai.toast.vip_promoted",
            localeCode: localeCode,
            rec.effectiveTitle
        )
        feedbackIsError = false
    }

    func filterDirectoryByDomain(_ domain: String) {
        activeMode = .directory
        selectedFilter = .all
        searchQuery = domain
        feedbackMessage = ContactsAiStrategistL10n.format(
            "contacts_ai.toast.filtered_domain",
            localeCode: localeCode,
            domain
        )
        feedbackIsError = false
    }

    func openOutreachForContact(
        email: String,
        displayName: String,
        domain: String,
        suggestedLanguage: TranslationTargetLanguage?
    ) {
        let norm = ContactsDirectoryBuilder.normalizeEmail(email)
        let cleanName = ContactsDirectoryBuilder.cleanDisplayName(displayName, email: norm)
        let formatted: String
        if norm.isEmpty {
            formatted = ""
        } else {
            formatted = ContactSuggestion(
                email: norm,
                displayName: cleanName,
                interactionCount: 1,
                lastUsedTs: 0,
                isPinned: false,
                source: .mailbox
            ).formattedRecipient
        }
        let resolvedDomain = domain.isEmpty ? ContactsDiscoveryEngine.extractDomain(from: norm) : domain
        let lang = suggestedLanguage ?? ContactsAiStrategistEngine.inferLanguage(
            email: norm,
            displayName: cleanName,
            domain: resolvedDomain
        )
        aiOutreachTarget = ContactsAiOutreachTarget(
            id: "contact:\(norm.isEmpty ? resolvedDomain : norm)",
            title: cleanName.isEmpty ? (norm.isEmpty ? resolvedDomain : norm) : cleanName,
            recipients: formatted.isEmpty ? [] : [formatted],
            domainHint: resolvedDomain.isEmpty ? nil : resolvedDomain,
            suggestedLanguage: lang,
            isGroup: false,
            defaultRole: .to
        )
    }

    func openOutreachForDomain(_ domain: String, organizationLabel: String?) {
        let normDomain = domain.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let dirMembers = domainGroups.first(where: { $0.domain == normDomain })?.members.map(\.formattedRecipient)
            ?? allRecords.filter { $0.domain == normDomain }.map(\.formattedRecipient)
        let candMembers = discoverCandidates.filter { $0.domain == normDomain }.map(\.formattedRecipient)

        var seen = Set<String>()
        var combined: [String] = []
        for item in dirMembers + candMembers {
            let norm = ContactsDirectoryBuilder.normalizeEmail(item)
            if seen.insert(norm).inserted {
                combined.append(item)
            }
        }
        if combined.isEmpty, let firstFallback = allRecords.first {
            combined = [firstFallback.formattedRecipient]
        }

        let label = (organizationLabel?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap {
            $0.isEmpty ? nil : $0
        } ?? ContactsAiStrategistEngine.organizationName(from: normDomain)
        let inferred = ContactsAiStrategistEngine.inferLanguage(
            email: combined.first ?? "",
            displayName: label,
            domain: normDomain
        )
        aiOutreachTarget = ContactsAiOutreachTarget(
            id: "domain:\(normDomain)",
            title: label,
            recipients: combined,
            domainHint: normDomain,
            suggestedLanguage: inferred,
            isGroup: true,
            defaultRole: .to
        )
    }

    func openGeneralOutreach() {
        if let topVip = allRecords.first(where: \.isVip) ?? allRecords.first {
            openOutreachForContact(
                email: topVip.email,
                displayName: topVip.displayName,
                domain: topVip.domain,
                suggestedLanguage: ContactsAiStrategistEngine.inferLanguage(
                    email: topVip.email,
                    displayName: topVip.displayName,
                    domain: topVip.domain
                )
            )
            return
        }
        if let firstCand = discoverCandidates.first {
            openOutreachForContact(
                email: firstCand.email,
                displayName: firstCand.displayName,
                domain: firstCand.domain,
                suggestedLanguage: ContactsAiStrategistEngine.inferLanguage(
                    email: firstCand.email,
                    displayName: firstCand.displayName,
                    domain: firstCand.domain
                )
            )
            return
        }
        aiOutreachTarget = ContactsAiOutreachTarget(
            id: "general",
            title: ContactsAiStrategistL10n.string("contacts_ai.outreach.title", localeCode: localeCode),
            recipients: [],
            domainHint: nil,
            suggestedLanguage: resolvedDefaultContactsAiLanguage(),
            isGroup: false,
            defaultRole: .to
        )
    }

    func copyAiNetworkBriefMarkdown() {
        guard let report = aiNetworkReport else { return }
        let md = ContactsAiStrategistEngine.exportNetworkBriefMarkdown(report: report, localeCode: localeCode)
        store.copyWithToast(
            value: md,
            label: ContactsAiStrategistL10n.string("contacts_ai.toast.brief_copied", localeCode: localeCode)
        )
    }

    func openAiSettings() {
        dismiss()
        store.selectedSettingsTab = .ai
        openSettings()
    }
}
