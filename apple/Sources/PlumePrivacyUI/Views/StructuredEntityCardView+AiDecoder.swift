#if canImport(AppKit)
import AppKit
#endif
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumePrivacyKit
import SwiftUI

extension StructuredEntityCardView {
    var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }

    func resolvedTargetLanguage(for entityId: String) -> StructuredEntityAiLanguage {
        if let selected = aiTargetLangByEntityId[entityId] {
            return selected
        }
        let pref = store.settings.ai.targetLanguage.trimmingCharacters(in: .whitespacesAndNewlines)
        if !pref.isEmpty {
            return StructuredEntityAiLanguage.from(code: pref)
        }
        return StructuredEntityAiLanguage.default(forLocale: localeCode)
    }

    // MARK: - Footer Entry Bar & Inline Drawer Slot

    @ViewBuilder
    func aiDecoderFooterBar(for entity: StructuredEntity) -> some View {
        let isExpanded = expandedAiEntityIds.contains(entity.id)
        let isLoading = loadingAiEntityIds.contains(entity.id)
        let decode = aiDecodeByEntityId[entity.id]

        VStack(alignment: .leading, spacing: PlumeMetrics.space1 + 2) {
            Rectangle()
                .fill(palette.borderSubtle.opacity(0.75))
                .frame(height: 1)

            PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                PlumeSubtlePillButton(
                    title: StructuredEntityAiL10n.string(
                        isExpanded ? "entity_ai.card.hide_btn" : "entity_ai.card.decode_btn",
                        localeCode: localeCode
                    ),
                    systemImage: "sparkles",
                    prominentTint: isExpanded ? palette.accentAi : nil,
                    horizontalPadding: 8,
                    isLoading: isLoading
                ) {
                    toggleAiDecode(for: entity)
                }
                .help(StructuredEntityAiL10n.string("entity_ai.card.decode_help", localeCode: localeCode))
                .fixedSize(horizontal: true, vertical: false)

                PlumeSubtlePillButton(
                    title: StructuredEntityAiL10n.string("entity_ai.card.studio_btn", localeCode: localeCode),
                    systemImage: "sparkles.rectangle.stack",
                    horizontalPadding: 8
                ) {
                    openStudio(for: entity)
                }
                .help(StructuredEntityAiL10n.string("entity_ai.card.studio_help", localeCode: localeCode))
                .fixedSize(horizontal: true, vertical: false)

                if let decode {
                    factGuardPill(for: decode.factGuard)
                }
            }
        }
        .padding(.top, 2)
    }

    @ViewBuilder
    private func factGuardPill(for report: StructuredEntityFactGuardReport) -> some View {
        if report.totalCount > 0 {
            let fg = report.isAllPreserved ? palette.accentSuccess : palette.accentWarning
            let bg = report.isAllPreserved ? palette.accentSuccessSoft : palette.accentWarningSoft
            HStack(spacing: 4) {
                Image(systemName: report.isAllPreserved ? "lock.shield.fill" : "exclamationmark.triangle.fill")
                    .font(.system(size: 10, weight: .semibold))
                Text(
                    StructuredEntityAiL10n.format(
                        "entity_ai.card.fact_guard_short",
                        localeCode: localeCode,
                        Int64(report.matchedCount),
                        Int64(report.totalCount)
                    )
                )
                .font(.system(size: 10.5, weight: .semibold))
                .lineLimit(1)
            }
            .foregroundStyle(fg)
            .padding(.horizontal, 7.5)
            .padding(.vertical, 4)
            .background(Capsule().fill(bg))
            .fixedSize(horizontal: true, vertical: false)
        }
    }

    @ViewBuilder
    func aiDecoderInlineSection(for entity: StructuredEntity) -> some View {
        if expandedAiEntityIds.contains(entity.id) {
            let targetBinding = Binding<StructuredEntityAiLanguage>(
                get: { resolvedTargetLanguage(for: entity.id) },
                set: { newLang in
                    aiTargetLangByEntityId[entity.id] = newLang
                    scheduleAiDecode(for: entity, forceRefresh: false)
                }
            )
            StructuredEntityAiDrawerView(
                entity: entity,
                decode: aiDecodeByEntityId[entity.id],
                isLoading: loadingAiEntityIds.contains(entity.id),
                errorMessage: aiErrorByEntityId[entity.id],
                isAiEnabled: store.settings.ai.enabled,
                isDemoActive: isDemoActive,
                localeCode: localeCode,
                targetLanguage: targetBinding,
                showSecondaryBilingual: $showAiSecondaryBilingual,
                onRefresh: {
                    scheduleAiDecode(for: entity, forceRefresh: true)
                },
                onCopyMarkdown: {
                    copyDecodeMarkdown(for: entity)
                },
                onCopyFieldValue: { fieldId, value in
                    copyValue(value, fieldId: fieldId)
                },
                onOpenStudio: {
                    openStudio(for: entity)
                },
                onOpenAiSettings: {
                    store.selectedSettingsTab = .ai
                    openSettings()
                }
            )
            .padding(.top, PlumeMetrics.space1)
            .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
        }
    }

    @ViewBuilder
    func aiStudioSheetContent(for entity: StructuredEntity) -> some View {
        let context = currentEmailContext(for: entity)
        let targetLang = resolvedTargetLanguage(for: entity.id)
        StructuredEntityAiStudioSheetView(
            store: store,
            entity: entity,
            emailContext: context,
            initialDecode: aiDecodeByEntityId[entity.id],
            initialTargetLanguage: targetLang,
            onDecodeUpdated: { updated in
                aiDecodeByEntityId[entity.id] = updated
            },
            onOpenInCompose: { recipient, subject, body, lang in
                openActionDraftInCompose(
                    subject: subject,
                    body: body,
                    targetLanguage: lang,
                    recipient: recipient
                )
            }
        )
    }

    // MARK: - Decode Orchestration

    func toggleAiDecode(for entity: StructuredEntity) {
        let id = entity.id
        let opening = !expandedAiEntityIds.contains(id)
        PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
            if opening {
                expandedAiEntityIds.insert(id)
            } else {
                expandedAiEntityIds.remove(id)
            }
        }
        let targetLang = resolvedTargetLanguage(for: id)
        if opening && (aiDecodeByEntityId[id] == nil || aiDecodeByEntityId[id]?.targetLanguage != targetLang) {
            scheduleAiDecode(for: entity, forceRefresh: false)
        }
    }

    func openStudio(for entity: StructuredEntity) {
        let id = entity.id
        if aiDecodeByEntityId[id] == nil {
            scheduleAiDecode(for: entity, forceRefresh: false)
        }
        studioTargetEntity = entity
    }

    func scheduleAiDecode(for entity: StructuredEntity, forceRefresh: Bool) {
        let id = entity.id
        aiDecodeTasks[id]?.cancel()
        aiDecodeTasks[id] = Task {
            await runAiDecode(for: entity, forceRefresh: forceRefresh)
        }
    }

    func runAiDecode(for entity: StructuredEntity, forceRefresh: Bool) async {
        let id = entity.id
        let targetLang = resolvedTargetLanguage(for: id)
        let context = currentEmailContext(for: entity)
        let isAiLive = store.settings.ai.enabled

        aiErrorByEntityId[id] = nil
        let cacheKey = StructuredEntityAiEngine.cacheKey(
            entityId: id,
            targetLanguage: targetLang,
            userLocaleCode: localeCode
        )

        if !forceRefresh,
           !isDemoActive,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           let cached = StructuredEntityAiEngine.decodeCachedResult(cachedJson),
           !(isAiLive && cached.isHeuristicFallback)
        {
            guard !Task.isCancelled else { return }
            aiDecodeByEntityId[id] = cached.withSourceKind(.cached)
            return
        }

        let heuristic = StructuredEntityAiEngine.buildHeuristicDecode(
            entity: entity,
            subject: context.subject,
            bodySnippet: context.bodySnippet,
            targetLanguage: targetLang,
            userLocaleCode: localeCode,
            isDemo: isDemoActive,
            sourceKind: isDemoActive ? .demoFixture : .heuristic
        )

        if isAiLive {
            loadingAiEntityIds.insert(id)
            defer { loadingAiEntityIds.remove(id) }

            let startedAt = Date()
            let sourceLang = StructuredEntityAiEngine.inferSourceLanguage(
                subject: context.subject,
                body: context.bodySnippet,
                entity: entity
            )
            let prompt = StructuredEntityAiEngine.buildDecodePrompt(
                entity: entity,
                subject: context.subject,
                bodySnippet: context.bodySnippet,
                sourceLanguage: sourceLang,
                targetLanguage: targetLang
            )
            let glossary = StructuredEntityAiEngine.buildTranslationGlossary(for: entity)

            do {
                let res = try await store.client.aiTranslateText(
                    subject: prompt.subject,
                    body: prompt.body,
                    targetLanguage: targetLang.aiLanguageCode,
                    tone: "formal",
                    glossary: glossary.isEmpty ? nil : glossary
                )
                guard !Task.isCancelled else { return }
                let elapsedMs = max(1, Int(Date().timeIntervalSince(startedAt) * 1000))
                let parsed = StructuredEntityAiEngine.parseAiDecodeResponse(
                    translatedSubject: res.translatedSubject,
                    translatedBody: res.translatedBody,
                    entity: entity,
                    sourceLanguage: sourceLang,
                    targetLanguage: targetLang,
                    userLocaleCode: localeCode,
                    heuristicFallback: heuristic,
                    latencyMs: elapsedMs
                )
                aiDecodeByEntityId[id] = parsed
                if !isDemoActive, let encoded = StructuredEntityAiEngine.encodeDecodeResult(parsed) {
                    try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
                }
                return
            } catch {
                guard !Task.isCancelled else { return }
                if !isDemoActive {
                    aiErrorByEntityId[id] = error.localizedDescription
                }
            }
        }

        guard !Task.isCancelled else { return }
        aiDecodeByEntityId[id] = heuristic
    }

    func currentEmailContext(for entity: StructuredEntity) -> StructuredEntityEmailContext {
        if let detail = store.selectedDetail {
            let trimmedBody = detail.textBody.trimmingCharacters(in: .whitespacesAndNewlines)
            let snippet = trimmedBody.isEmpty ? detail.summary.snippet : String(trimmedBody.prefix(1400))
            return StructuredEntityEmailContext(
                subject: detail.summary.subject,
                bodySnippet: snippet,
                senderName: detail.summary.from.name ?? detail.summary.from.address,
                senderAddress: detail.summary.from.address
            )
        }
        return StructuredEntityAiDemoFixtures.context(for: entity, localeCode: localeCode)
    }

    // MARK: - Compose Handoff & Markdown Export

    func openActionDraftInCompose(
        subject: String,
        body: String,
        targetLanguage: StructuredEntityAiLanguage,
        recipient: String
    ) {
        store.cancelActiveDraftStream()
        let accountId = store.selectedDetail?.summary.accountId ?? store.preferredAccountId
        let bodyWithSignature = ComposeSignatureHelper.applyInitialSignature(
            body: body,
            signature: store.signatureForAccount(id: accountId)
        )
        store.composeState = ComposeDraftState(
            accountId: accountId,
            to: recipient.trimmingCharacters(in: .whitespacesAndNewlines),
            cc: "",
            bcc: "",
            subject: subject,
            body: bodyWithSignature,
            inReplyTo: nil,
            references: [],
            suggestedTranslateLanguage: targetLanguage.translationTargetLanguage
        )
        store.lastComposeError = nil
        openWindow(id: "compose")
        store.showActionToast(StructuredEntityAiL10n.string("entity_ai.studio.toast_compose_ready", localeCode: localeCode))
    }

    func copyDecodeMarkdown(for entity: StructuredEntity) {
        guard let decode = aiDecodeByEntityId[entity.id] else { return }
        let md = StructuredEntityAiEngine.buildMarkdownExport(
            entity: entity,
            decode: decode,
            draft: nil,
            localeCode: localeCode
        )
        #if canImport(AppKit)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(md, forType: .string)
        #endif
        store.showActionToast(StructuredEntityAiL10n.string("entity_ai.drawer.toast_copied_md", localeCode: localeCode))
    }
}
