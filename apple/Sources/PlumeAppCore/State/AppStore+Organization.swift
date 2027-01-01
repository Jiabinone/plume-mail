import AppKit
import Foundation
import PlumeClient
import PlumeModels
import SwiftUI

package extension AppStore {
    // MARK: - Custom Color Labels

    func loadLabels() async {
        do {
            labels = try await client.listLabels()
        } catch {
            if isConnected {
                showError(error.localizedDescription)
            }
        }
    }

    @discardableResult
    func upsertLabel(_ label: MailLabel) async -> MailLabel? {
        let existing = labels.first(where: { !$0.id.isEmpty && $0.id == label.id })
        do {
            let saved = try await client.upsertLabel(label)
            if let idx = labels.firstIndex(where: { $0.id == saved.id }) {
                labels[idx] = saved
            } else {
                labels.append(saved)
            }
            for i in messages.indices {
                if let lIdx = messages[i].labels.firstIndex(where: { $0.id == saved.id }) {
                    messages[i].labels[lIdx] = saved
                }
            }
            for i in threadMessages.indices {
                if let lIdx = threadMessages[i].labels.firstIndex(where: { $0.id == saved.id }) {
                    threadMessages[i].labels[lIdx] = saved
                }
            }
            if let lIdx = selectedDetail?.summary.labels.firstIndex(where: { $0.id == saved.id }) {
                selectedDetail?.summary.labels[lIdx] = saved
            }
            showActionToast(
                existing != nil
                    ? lf("labels.toast.updated", saved.name)
                    : lf("labels.toast.created", saved.name)
            )
            if selection == .label(saved.id) || (existing != nil && existing?.name != saved.name) {
                await loadMessages(preservingMessageId: selectedMessageId)
            }
            return saved
        } catch {
            showActionToast(l("labels.toast.failed"))
            showError(error.localizedDescription)
            return nil
        }
    }

    @discardableResult
    func deleteLabel(id: String) async -> Bool {
        do {
            try await client.deleteLabel(id: id)
            labels.removeAll { $0.id == id }
            for i in messages.indices {
                messages[i].labels.removeAll { $0.id == id }
            }
            for i in threadMessages.indices {
                threadMessages[i].labels.removeAll { $0.id == id }
            }
            selectedDetail?.summary.labels.removeAll { $0.id == id }
            if selection == .label(id) {
                selection = .smart(.unifiedInbox)
                await loadMessages()
            }
            showActionToast(l("labels.toast.deleted"))
            return true
        } catch {
            showActionToast(l("labels.toast.failed"))
            showError(error.localizedDescription)
            return false
        }
    }

    func toggleMessageLabel(messageId: String, labelId: String) async {
        let currentLabels = messages.first(where: { $0.id == messageId })?.labels
            ?? (selectedDetail?.summary.id == messageId ? selectedDetail?.summary.labels : nil)
            ?? []
        var nextIds = currentLabels.map(\.id)
        let removing: Bool
        if let idx = nextIds.firstIndex(of: labelId) {
            nextIds.remove(at: idx)
            removing = true
        } else {
            nextIds.append(labelId)
            removing = false
        }
        do {
            let updatedLabels = try await client.setMessageLabels(messageId: messageId, labelIds: nextIds)
            if let idx = messages.firstIndex(where: { $0.id == messageId }) {
                messages[idx].labels = updatedLabels
            }
            if let tIdx = threadMessages.firstIndex(where: { $0.id == messageId }) {
                threadMessages[tIdx].labels = updatedLabels
            }
            if selectedDetail?.summary.id == messageId {
                selectedDetail?.summary.labels = updatedLabels
            }
            await loadLabels()
            if removing && selection == .label(labelId) {
                await loadMessages()
            }
        } catch {
            showActionToast(l("labels.toast.failed"))
            showError(error.localizedDescription)
        }
    }

    func batchSetMessageLabels(
        messageIds: [String],
        addLabelIds: [String],
        removeLabelIds: [String]
    ) async {
        guard !messageIds.isEmpty, (!addLabelIds.isEmpty || !removeLabelIds.isEmpty) else { return }
        do {
            let updated = try await client.batchSetMessageLabels(
                messageIds: messageIds,
                addLabelIds: addLabelIds,
                removeLabelIds: removeLabelIds
            )
            showActionToast(lf("labels.toast.bulk_applied", Int64(updated)))
            await loadLabels()
            await loadMessages(preservingMessageId: selectedMessageId)
        } catch {
            showActionToast(l("labels.toast.failed"))
            showError(error.localizedDescription)
        }
    }

    // MARK: - Saved Smart Views

    func saveSavedSearch(
        id: String = "",
        name: String,
        query: String,
        icon: String = "bookmark.fill",
        color: String = "indigo"
    ) async -> SavedSearch? {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty, !trimmedQuery.isEmpty else { return nil }
        let existingPosition = savedSearches.first(where: { $0.id == id })?.position
        let nextPosition = (savedSearches.map(\.position).max() ?? -1) + 1
        let draft = SavedSearch(
            id: id,
            name: trimmedName,
            query: trimmedQuery,
            icon: icon,
            color: color,
            position: existingPosition ?? nextPosition
        )
        do {
            let saved = try await client.upsertSavedSearch(draft)
            if let idx = savedSearches.firstIndex(where: { $0.id == saved.id }) {
                savedSearches[idx] = saved
            } else {
                savedSearches.append(saved)
            }
            activeSavedSearchId = saved.id
            showActionToast(lf("toast.saved_view_saved", saved.name))
            return saved
        } catch {
            showError(error.localizedDescription)
            return nil
        }
    }

    func deleteSavedSearch(id: String) async {
        let previous = savedSearches
        savedSearches.removeAll { $0.id == id }
        if activeSavedSearchId == id {
            activeSavedSearchId = nil
        }
        do {
            _ = try await client.deleteSavedSearch(id: id)
            showActionToast(l("toast.saved_view_deleted"))
        } catch {
            savedSearches = previous
            showError(error.localizedDescription)
        }
    }

    func applySavedSearch(_ saved: SavedSearch) {
        activeSavedSearchId = saved.id
        if selection != .smart(.unifiedInbox) {
            suppressNextSelectionReload = true
            selection = .smart(.unifiedInbox)
        }
        inboxTriageFilter = .all
        unreadOnly = false
        remoteSearch = false
        invalidateAiSearchExplanation(bumpGeneration: true)
        searchText = saved.query
        Task { await loadMessages() }
    }

    // MARK: - Quick Reply Templates

    func saveReplyTemplate(
        id: String = "",
        title: String,
        shortcut: String,
        body: String
    ) async -> ReplyTemplate? {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedBody = body.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty, !trimmedBody.isEmpty else { return nil }
        let existingUsage = replyTemplates.first(where: { $0.id == id })?.usageCount ?? 0
        let draft = ReplyTemplate(
            id: id,
            title: trimmedTitle,
            shortcut: ReplyTemplateRenderer.normalizeShortcut(shortcut),
            body: trimmedBody,
            usageCount: existingUsage
        )
        do {
            let saved = try await client.upsertReplyTemplate(draft)
            if let idx = replyTemplates.firstIndex(where: { $0.id == saved.id }) {
                replyTemplates[idx] = saved
            } else {
                replyTemplates.insert(saved, at: 0)
            }
            showActionToast(l("toast.template_saved"))
            return saved
        } catch {
            showError(error.localizedDescription)
            return nil
        }
    }

    func deleteReplyTemplate(id: String) async {
        let previous = replyTemplates
        replyTemplates.removeAll { $0.id == id }
        do {
            _ = try await client.deleteReplyTemplate(id: id)
            showActionToast(l("toast.template_deleted"))
        } catch {
            replyTemplates = previous
            showError(error.localizedDescription)
        }
    }

    func composeTemplateContext() -> ReplyTemplateRenderer.Context {
        let parsedFirst = AccountOnboardingHelper.parseRecipientAddresses(composeState.to).first
        let parsedEmail = parsedFirst?.address.trimmingCharacters(in: .whitespacesAndNewlines)
        var resolvedName = parsedFirst?.name?.trimmingCharacters(in: .whitespacesAndNewlines)
        if (resolvedName?.isEmpty ?? true), let email = parsedEmail, !email.isEmpty {
            if let detailFrom = selectedDetail?.summary.from,
               detailFrom.address.caseInsensitiveCompare(email) == .orderedSame,
               let detailName = detailFrom.name?.trimmingCharacters(in: .whitespacesAndNewlines),
               !detailName.isEmpty {
                resolvedName = detailName
            } else if let matched = messages.first(where: { $0.from.address.caseInsensitiveCompare(email) == .orderedSame }),
                      let msgName = matched.from.name?.trimmingCharacters(in: .whitespacesAndNewlines),
                      !msgName.isEmpty {
                resolvedName = msgName
            }
        }
        let myName = accounts.first(where: { $0.id == composeState.accountId })?.email.name
            ?? accounts.first(where: { $0.id == composeState.accountId })?.displayName
        return ReplyTemplateRenderer.Context(
            senderName: resolvedName,
            senderEmail: parsedEmail,
            subject: composeState.subject,
            myName: myName
        )
    }

    func insertReplyTemplateIntoCompose(_ template: ReplyTemplate) {
        let rendered = ReplyTemplateRenderer.render(
            body: template.body,
            context: composeTemplateContext()
        )
        composeState.body = ReplyTemplateRenderer.insertRendered(rendered, into: composeState.body)
        recordReplyTemplateUsageInBackground(template.id)
    }

    @discardableResult
    func expandTrailingSlashInCompose() -> Bool {
        guard let expansion = ReplyTemplateRenderer.expandTrailingSlash(
            in: composeState.body,
            templates: replyTemplates,
            context: composeTemplateContext()
        ) else {
            return false
        }
        composeState.body = expansion.expanded
        recordReplyTemplateUsageInBackground(expansion.matchedTemplate.id)
        return true
    }

    func recordReplyTemplateUsageInBackground(_ templateId: String) {
        if let idx = replyTemplates.firstIndex(where: { $0.id == templateId }) {
            replyTemplates[idx].usageCount += 1
        }
        Task {
            if let updated = try? await client.recordReplyTemplateUse(id: templateId),
               let idx = replyTemplates.firstIndex(where: { $0.id == updated.id }) {
                replyTemplates[idx] = updated
            }
        }
    }

    // MARK: - Sender Dossier & Thread Timeline

    func fetchSenderProfile(senderAddr: String, recentLimit: Int = 5) async throws -> SenderProfile {
        try await client.getSenderProfile(senderAddr: senderAddr, recentLimit: recentLimit)
    }

    func filterMessagesBySender(_ senderAddr: String) {
        let trimmed = senderAddr.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        activeSavedSearchId = nil
        if selection != .smart(.unifiedInbox) {
            suppressNextSelectionReload = true
            selection = .smart(.unifiedInbox)
        }
        inboxTriageFilter = .all
        unreadOnly = false
        remoteSearch = false
        invalidateAiSearchExplanation(bumpGeneration: true)
        searchText = SearchQueryParser.applyingChip(
            SearchFilterChip(kind: .from, value: trimmed),
            to: ""
        )
        Task { await loadMessages() }
    }

    func openThreadMessage(id: String) async {
        guard selectedMessageId != id else { return }
        selectedMessageId = id
        if messages.contains(where: { $0.id == id }) {
            suppressNextMultiSelectLoadForId = id
            selectedMessageIds = [id]
        }
        await loadMessageDetail(id: id, allowRemote: false)
    }

    // MARK: - Per-Sender Reading Preferences

    func senderPreference(for email: String) -> SenderPreference? {
        let norm = SenderPreference.normalizedAddress(email)
        guard !norm.isEmpty else { return nil }
        return senderPreferencesByAddress[norm]
    }

    func resolvedLightPaperDefault(for senderAddr: String) -> Bool {
        SenderPreferenceResolver.resolve(
            senderPreference: senderPreference(for: senderAddr),
            globalAutoTranslateForeign: autoTranslateForeignEmails,
            globalEngine: preferredTranslationEngine,
            textSample: "",
            nativeTarget: defaultTranslationTarget
        ).forceLightPaper
    }

    func replaceSenderPreferences(_ list: [SenderPreference]) {
        senderPreferences = list
        senderPreferencesByAddress = Dictionary(
            list.map { (SenderPreference.normalizedAddress($0.senderAddr), $0) },
            uniquingKeysWith: { _, latest in latest }
        )
    }

    func upsertLocalSenderPreference(_ pref: SenderPreference?, forNormalizedAddress norm: String) {
        if let pref, !pref.isEmpty {
            senderPreferencesByAddress[norm] = pref
            if let idx = senderPreferences.firstIndex(where: { SenderPreference.normalizedAddress($0.senderAddr) == norm }) {
                senderPreferences[idx] = pref
            } else {
                senderPreferences.insert(pref, at: 0)
            }
        } else {
            senderPreferencesByAddress.removeValue(forKey: norm)
            senderPreferences.removeAll { SenderPreference.normalizedAddress($0.senderAddr) == norm }
        }
    }

    func saveSenderLightPaperPreference(
        for senderAddr: String,
        forceLightPaper: Bool,
        autoRecommendedLightPaper: Bool = false
    ) async {
        let norm = SenderPreference.normalizedAddress(senderAddr)
        guard !norm.isEmpty else { return }

        let seq = (senderPrefMutationSeq[norm] ?? 0) + 1
        senderPrefMutationSeq[norm] = seq

        let previous = senderPreferencesByAddress[norm]
        var updated = previous ?? SenderPreference(senderAddr: norm)
        updated.senderAddr = norm
        updated.forceLightPaper = forceLightPaper ? true : (autoRecommendedLightPaper ? false : nil)

        upsertLocalSenderPreference(updated.isEmpty ? nil : updated, forNormalizedAddress: norm)

        do {
            let persisted = try await client.upsertSenderPreference(updated)
            guard senderPrefMutationSeq[norm] == seq else { return }
            upsertLocalSenderPreference(persisted, forNormalizedAddress: norm)
        } catch {
            guard senderPrefMutationSeq[norm] == seq else { return }
            upsertLocalSenderPreference(previous, forNormalizedAddress: norm)
            showError(error.localizedDescription)
        }
    }

    func rememberSenderTranslationPreference(
        for senderAddr: String,
        autoTranslate: Bool,
        displayMode: TranslationDisplayMode?,
        engine: TranslationEngine?
    ) async {
        let norm = SenderPreference.normalizedAddress(senderAddr)
        guard !norm.isEmpty else { return }

        let seq = (senderPrefMutationSeq[norm] ?? 0) + 1
        senderPrefMutationSeq[norm] = seq

        let previous = senderPreferencesByAddress[norm]
        var updated = previous ?? SenderPreference(senderAddr: norm)
        updated.senderAddr = norm
        updated.autoTranslate = autoTranslate
        updated.displayMode = displayMode?.rawValue
        updated.engine = engine?.rawValue

        upsertLocalSenderPreference(updated.isEmpty ? nil : updated, forNormalizedAddress: norm)

        do {
            let persisted = try await client.upsertSenderPreference(updated)
            guard senderPrefMutationSeq[norm] == seq else { return }
            upsertLocalSenderPreference(persisted, forNormalizedAddress: norm)
            showActionToast(l("toast.sender_pref_saved"))
        } catch {
            guard senderPrefMutationSeq[norm] == seq else { return }
            upsertLocalSenderPreference(previous, forNormalizedAddress: norm)
            showError(error.localizedDescription)
        }
    }

    func resetSenderPreference(for senderAddr: String) async {
        let norm = SenderPreference.normalizedAddress(senderAddr)
        guard !norm.isEmpty else { return }

        let seq = (senderPrefMutationSeq[norm] ?? 0) + 1
        senderPrefMutationSeq[norm] = seq

        let previous = senderPreferencesByAddress[norm]
        upsertLocalSenderPreference(nil, forNormalizedAddress: norm)

        do {
            _ = try await client.deleteSenderPreference(senderAddr: norm)
            guard senderPrefMutationSeq[norm] == seq else { return }
            applyLocalVipFlag(senderNorm: norm, isVip: false)
            showActionToast(l("toast.sender_pref_reset"))
            async let countsTask: Void = refreshCounts()
            async let subsTask: Void = loadSubscriptions()
            _ = await (countsTask, subsTask)
            if selection == .smart(.unifiedInbox) && inboxTriageFilter == .vip {
                await loadMessages()
            }
        } catch {
            guard senderPrefMutationSeq[norm] == seq else { return }
            upsertLocalSenderPreference(previous, forNormalizedAddress: norm)
            showError(error.localizedDescription)
        }
    }

    // MARK: - Smart Mail Rules

    func refreshMailRules() async {
        do {
            mailRules = try await client.listMailRules()
        } catch {
            ruleErrorMessage = error.localizedDescription
        }
    }

    func openNewRuleEditor(template: MailRule? = nil) {
        ruleErrorMessage = nil
        let draftRule: MailRule
        if let template {
            draftRule = template
        } else {
            let nextPriority = (mailRules.map(\.priority).max() ?? 0) + 10
            draftRule = MailRule(
                id: "",
                name: "",
                enabled: true,
                accountId: nil,
                matchMode: .all,
                conditions: [RuleCondition(field: .from, op: .contains, value: "")],
                actions: [RuleAction(kind: .archive)],
                stopProcessing: false,
                priority: nextPriority
            )
        }
        mailRuleEditorSession = MailRuleEditorSession(
            rule: draftRule,
            isEditingExisting: false
        )
    }

    func openEditRuleEditor(_ rule: MailRule) {
        ruleErrorMessage = nil
        mailRuleEditorSession = MailRuleEditorSession(
            rule: rule,
            isEditingExisting: true
        )
    }

    func openRuleCreatorForSender(address: String, name: String?, accountId: String?) {
        selectedSettingsTab = .rules
        ruleErrorMessage = nil
        ruleStatusMessage = nil
        mailRuleEditorSession = MailRuleEditorSession(
            rule: MailRuleHelper.draftForSender(
                address: address,
                name: name,
                accountId: accountId,
                localeCode: effectiveLocaleCode
            ),
            isEditingExisting: false
        )
    }

    func dismissRuleEditor() {
        mailRuleEditorSession = nil
    }

    @discardableResult
    func saveMailRule(_ rule: MailRule) async -> Bool {
        if let validationError = MailRuleHelper.clientValidationError(for: rule, localeCode: effectiveLocaleCode) {
            ruleErrorMessage = validationError
            return false
        }
        do {
            let saved = try await client.upsertMailRule(rule)
            if let refreshed = try? await client.listMailRules() {
                mailRules = refreshed
            } else if let idx = mailRules.firstIndex(where: { $0.id == saved.id }) {
                mailRules[idx] = saved
            } else {
                mailRules.append(saved)
            }
            ruleErrorMessage = nil
            ruleStatusMessage = l("rules.status.saved")
            return true
        } catch {
            ruleErrorMessage = error.localizedDescription
            return false
        }
    }

    func toggleMailRuleEnabled(_ rule: MailRule) async {
        var updated = rule
        updated.enabled.toggle()
        if let idx = mailRules.firstIndex(where: { $0.id == rule.id }) {
            mailRules[idx] = updated
        }
        do {
            let saved = try await client.upsertMailRule(updated)
            if let idx = mailRules.firstIndex(where: { $0.id == saved.id }) {
                mailRules[idx] = saved
            }
            ruleErrorMessage = nil
        } catch {
            if let idx = mailRules.firstIndex(where: { $0.id == rule.id }) {
                mailRules[idx] = rule
            }
            ruleErrorMessage = error.localizedDescription
        }
    }

    func deleteMailRule(id: String) async {
        do {
            _ = try await client.deleteMailRule(id: id)
            mailRules.removeAll { $0.id == id }
            ruleErrorMessage = nil
            ruleStatusMessage = l("rules.status.deleted")
        } catch {
            ruleErrorMessage = error.localizedDescription
        }
    }

    func previewMailRule(_ rule: MailRule, limit: Int = 8) async throws -> RulePreviewResult {
        try await client.previewMailRule(rule, limit: limit)
    }

    func runMailRuleNow(id: String) async {
        guard !runningRuleIds.contains(id) else { return }
        runningRuleIds.insert(id)
        defer { runningRuleIds.remove(id) }

        do {
            let res = try await client.runMailRule(id: id)
            ruleErrorMessage = nil
            if res.matchedCount == 0 {
                ruleStatusMessage = l("rules.status.run_none")
            } else {
                ruleStatusMessage = lf("rules.status.run_matched", Int64(res.matchedCount))
            }
            await refreshMailRules()
            await refreshCounts()
            await loadMessages(preservingMessageId: selectedMessageId)
        } catch {
            ruleErrorMessage = error.localizedDescription
        }
    }

    func generateMailRuleWithAI(prompt: String, accountId: String? = nil) async {
        let trimmed = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !aiRuleParsing else { return }
        aiRuleParsing = true
        ruleErrorMessage = nil
        ruleStatusMessage = nil
        defer { aiRuleParsing = false }

        do {
            let parsed = try await client.aiParseMailRule(
                prompt: trimmed,
                accountId: accountId,
                targetLanguage: effectiveLocaleCode
            )
            mailRuleEditorSession = MailRuleEditorSession(
                rule: parsed.rule,
                isEditingExisting: false,
                aiExplanation: parsed.explanation,
                initialPreview: parsed.preview
            )
        } catch {
            ruleErrorMessage = error.localizedDescription
        }
    }
}
