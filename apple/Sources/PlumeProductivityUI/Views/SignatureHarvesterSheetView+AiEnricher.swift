import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeProductivityKit
import SwiftUI

/// Inline AI Radar drawer wiring, batch top-contact enrichment, CRM write-back,
/// and extracted KPI / feedback subviews keeping `SignatureHarvesterSheetView.swift` lean.
extension SignatureHarvesterSheetView {
    // MARK: - Header & Inline AI Drawer

    var aiHeaderTriggerButton: some View {
        Button {
            PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
                showAiDrawer.toggle()
            }
        } label: {
            Label(
                SignatureHarvesterAiL10n.string("sig_ai.trigger.button", localeCode: localeCode),
                systemImage: "sparkles"
            )
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
        }
        .buttonStyle(SettingsActionButtonStyle(variant: showAiDrawer ? .primary : .secondary, compact: true))
        .help(SignatureHarvesterAiL10n.string("sig_ai.trigger.help", localeCode: localeCode))
    }

    var aiDrawerSection: some View {
        let topCard = aiPortfolioAudit.topPriorityEmails.first.flatMap { topEmail in
            cards.first(where: { $0.email == topEmail && !$0.isDismissed })
        } ?? cards.first(where: { !$0.isDismissed })

        return SignatureHarvesterAiDrawerView(
            audit: aiPortfolioAudit,
            topCard: topCard,
            isExpanded: isAiDrawerExpanded,
            isBatchParsing: isAiBatchParsing,
            batchProgress: aiBatchProgress,
            batchTotal: aiBatchTotal,
            enrichedCount: aiEnrichedProfiles.count,
            localeCode: localeCode,
            onToggleExpanded: {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    isAiDrawerExpanded.toggle()
                }
            },
            onRefreshAudit: { refreshAiPortfolioAudit() },
            onDeepParseTop: { runBatchDeepParseTopContacts() },
            onOpenStudio: { card in openAiStudio(for: card) }
        )
    }

    var aiStudioSheetContent: some View {
        SignatureHarvesterAiStudioSheetView(
            store: store,
            cards: cards,
            bodiesByMessageId: bodiesByMessageId,
            contactStore: contactStore,
            selectedEmail: $selectedAiEmail,
            enrichedProfiles: $aiEnrichedProfiles,
            appliedEmails: aiAppliedEmails,
            isDemoActive: isDemoActive,
            onApplyEnrichment: { card, profile in
                applyAiEnrichment(card: card, profile: profile)
            }
        )
    }

    // MARK: - Extracted KPI Strip & Feedback Bar

    var kpiStrip: some View {
        HStack(spacing: PlumeMetrics.space2) {
            kpiTile(value: summary.totalCards, label: l("harvester.kpi.total"), tint: palette.inkPrimary)
            kpiTile(value: summary.withPhoneCount, label: l("harvester.kpi.phone"), tint: palette.accentPrimary)
            kpiTile(value: summary.withRoleCount, label: l("harvester.kpi.role"), tint: palette.accentAi)
            kpiTile(
                value: summary.newContactCount + summary.enrichableCount,
                label: l("harvester.kpi.actionable"),
                tint: palette.accentWarning
            )
            kpiTile(value: summary.mergedCount, label: l("harvester.kpi.merged"), tint: palette.accentSuccess)
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.canvasList.opacity(0.55))
    }

    func kpiTile(value: Int, label: String, tint: Color) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return VStack(spacing: 2) {
            Text("\(value)")
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(tint)
            Text(label)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    func feedbackBar(message: String, isError: Bool) -> some View {
        HStack(spacing: 6) {
            Image(systemName: isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .font(.system(size: 11.5))
                .foregroundStyle(isError ? palette.accentDanger : palette.accentSuccess)
            Text(message)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(isError ? palette.accentDanger : palette.inkSecondary)
                .lineLimit(1)
            Spacer()
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, 6)
        .background(palette.surfaceCard)
    }

    // MARK: - AI Orchestration & CRM Write-Back

    func refreshAiPortfolioAudit() {
        aiPortfolioAudit = SignatureHarvesterAiEngine.auditPortfolio(
            cards: cards,
            bodiesByMessageId: bodiesByMessageId,
            localeCode: localeCode
        )
    }

    func openAiStudio(for card: HarvestedContactCard?) {
        if let card {
            selectedAiEmail = card.email
        } else if selectedAiEmail == nil {
            selectedAiEmail = aiPortfolioAudit.topPriorityEmails.first ?? cards.first(where: { !$0.isDismissed })?.email
        }
        showAiStudioSheet = true
    }

    func runBatchDeepParseTopContacts() {
        guard !isAiBatchParsing else { return }
        let targetEmails = aiPortfolioAudit.topPriorityEmails.prefix(3)
        let targets = targetEmails.compactMap { email in
            cards.first(where: { $0.email == email && !$0.isDismissed })
        }
        guard !targets.isEmpty else { return }

        aiBatchTask?.cancel()
        isAiBatchParsing = true
        aiBatchProgress = 0
        aiBatchTotal = targets.count

        aiBatchTask = Task { @MainActor in
            var parsedCount = 0
            for card in targets {
                if Task.isCancelled { break }
                let rawSig = SignatureHarvesterAiEngine.extractSignatureSnippet(
                    from: bodiesByMessageId[card.sourceMessageId],
                    fallbackCard: card,
                    localeCode: localeCode
                )
                let glossary = SignatureHarvesterAiEngine.activeGlossaryEntries(
                    matching: [card.displayName, card.company ?? "", rawSig],
                    isDemo: isDemoActive,
                    localeCode: localeCode
                )
                let cacheKey = SignatureHarvesterAiEngine.enrichmentCacheKey(
                    card: card,
                    rawSignature: rawSig,
                    glossaryFingerprint: glossary.fingerprint,
                    localeCode: localeCode
                )

                var resolved: SignatureAiEnrichedProfile?
                if !isDemoActive,
                   let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
                   var cached = SignatureHarvesterAiEngine.decodeCache(
                       cachedJson,
                       as: SignatureAiEnrichedProfile.self,
                       skipDemoEntries: true,
                       isDemoPredicate: { $0.isDemoFallback || $0.isHeuristicFallback }
                   ) {
                    cached.fromCache = true
                    resolved = cached
                } else if isDemoActive || !store.settings.ai.enabled {
                    resolved = SignatureHarvesterAiEngine.demoEnrichedProfile(
                        for: card,
                        rawSignature: rawSig,
                        lockedGlossaryTerms: glossary.entries.map(\.source),
                        localeCode: localeCode,
                        markAsDemo: isDemoActive,
                        isHeuristic: !isDemoActive
                    )
                } else {
                    let prompt = SignatureHarvesterAiEngine.buildEnrichmentPrompt(
                        card: card,
                        rawSignature: rawSig,
                        glossary: glossary.entries,
                        outputLocale: localeCode
                    )
                    if let res = try? await store.client.aiCompleteText(
                        system: "Signature CRM Parse",
                        prompt: prompt,
                        scenario: "analysis",
                        outputLanguage: TranslationTargetLanguage.from(code: localeCode).aiLanguageCode,
                        responseFormat: "json",
                        glossary: TranslationGlossaryStore.shared.rpcGlossaryParams
                    ) {
                        let parsed = SignatureHarvesterAiEngine.parseEnrichmentResponse(
                            res.text,
                            card: card,
                            rawSignature: rawSig,
                            lockedGlossaryTerms: glossary.entries.map(\.source),
                            localeCode: localeCode
                        )
                        resolved = parsed
                        if let encoded = SignatureHarvesterAiEngine.encodeCache(parsed) {
                            try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
                        }
                    }
                }

                if let resolved {
                    aiEnrichedProfiles[card.email] = resolved
                }
                parsedCount += 1
                aiBatchProgress = parsedCount
            }

            isAiBatchParsing = false
            aiBatchTask = nil
            if parsedCount > 0 {
                feedbackMessage = SignatureHarvesterAiL10n.format("sig_ai.toast.batch_parsed", localeCode: localeCode, Int64(parsedCount))
                feedbackIsError = false
                if let firstTarget = targets.first {
                    selectedAiEmail = firstTarget.email
                }
            }
        }
    }

    func applyAiEnrichment(card: HarvestedContactCard, profile: SignatureAiEnrichedProfile) {
        var mergedPhones = card.phones
        var existingDigits = Set(mergedPhones.map { $0.filter(\.isNumber) })
        for phone in profile.directPhones {
            let digits = phone.filter(\.isNumber)
            if !digits.isEmpty && existingDigits.insert(digits).inserted {
                mergedPhones.append(phone)
            }
        }

        let updatedCard = HarvestedContactCard(
            email: card.email,
            displayName: profile.effectiveDisplayName,
            jobTitle: profile.localizedTitle(for: localeCode),
            company: profile.organization.isEmpty ? card.company : profile.organization,
            phones: mergedPhones,
            wechatId: profile.wechatId ?? card.wechatId,
            location: profile.officeLocation.isEmpty ? card.location : profile.officeLocation,
            socialLinks: card.socialLinks,
            sourceMessageId: card.sourceMessageId,
            sourceSubject: card.sourceSubject,
            extractedAtTs: card.extractedAtTs,
            confidence: max(card.confidence, 0.95),
            isExistingContact: true,
            isEnrichable: false,
            isDismissed: false,
            isMerged: true,
            isDemoSample: card.isDemoSample
        )

        harvesterStore.upsertCachedCards([updatedCard])
        harvesterStore.markMerged(emails: [updatedCard.email])
        let existingPinned = contactStore.suggestion(for: updatedCard.email)?.isPinned ?? false
        _ = contactStore.upsertManualContact(
            email: updatedCard.email,
            displayName: updatedCard.displayName,
            isPinned: existingPinned
        )
        aiAppliedEmails.insert(updatedCard.email)
        selectedEmails.remove(updatedCard.email)
        onContactsChanged()
        refreshCards()

        feedbackMessage = SignatureHarvesterAiL10n.format("sig_ai.toast.applied", localeCode: localeCode, profile.effectiveDisplayName)
        feedbackIsError = false
    }
}
