import PlumeAppCore
import PlumeClient
import PlumeComposeKit
import PlumeModels
import SwiftUI

extension ReplyTemplatesStudioSheetView {
    // MARK: - Inline AI Quick Actions Strip

    private func aiL(_ key: String) -> String {
        ReplyTemplateAiL10n.string(key, localeCode: locale)
    }

    var aiQuickActionsStrip: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
        return HStack(spacing: PlumeMetrics.space2) {
            HStack(spacing: 5) {
                Image(systemName: "sparkles")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
                Text(aiL("strip.title"))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.accentAi)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            aiQuickActionButton(title: aiL("strip.clone_lang"), icon: "globe") {
                activeAiLabMode = .translateVariant
            }
            aiQuickActionButton(title: aiL("strip.rewrite_tone"), icon: "slider.horizontal.3") {
                activeAiLabMode = .rewriteTone
            }
            aiQuickActionButton(title: aiL("strip.generate"), icon: "wand.and.stars") {
                activeAiLabMode = .generate
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(shape.fill(palette.accentAiSoft.opacity(palette.isDark ? 0.55 : 0.72)))
        .overlay(
            shape.strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.34 : 0.22), lineWidth: 1)
        )
    }

    private func aiQuickActionButton(
        title: String,
        icon: String,
        action: @escaping () -> Void
    ) -> some View {
        let pillShape = Capsule(style: .continuous)
        return Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: icon).font(.system(size: 10, weight: .semibold))
                Text(title)
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.medium)
                    .lineLimit(1)
            }
            .foregroundStyle(palette.inkPrimary)
            .padding(.horizontal, 8.5)
            .padding(.vertical, 4)
            .background(pillShape.fill(palette.surfaceCard))
            .overlay(pillShape.strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
        .focusEffectDisabled()
    }

    // MARK: - AI Lab Callbacks

    func applyAiGeneratedTemplate(_ result: ReplyTemplateAiGeneratedResult, loadOnly: Bool) async {
        let uniqueShortcut = ReplyTemplateAiEngine.ensureUniqueShortcut(result.shortcut, existing: allTemplates)
        let tag = result.language.languageTag

        if loadOnly {
            pendingDeleteId = nil
            isCreatingNew = true
            selectedId = nil
            draftTitle = result.title
            draftShortcut = uniqueShortcut
            draftCategory = result.category
            draftFavorite = false
            draftTagsText = tag
            draftBody = result.body
            statusBanner = (ReplyTemplateAiL10n.format("studio.ai_status.loaded_generated", localeCode: locale, result.title), false)
            return
        }

        let res = await persistTemplate(id: "", title: result.title, shortcut: uniqueShortcut, body: result.body)
        guard let saved = res.template else {
            statusBanner = (l("studio.error.save_failed"), true)
            return
        }

        studioStore.upsertMetadata(
            ReplyTemplateMetadata(templateId: saved.id, category: result.category, isFavorite: false, customTags: [tag])
        )
        selectTemplate(saved)
        statusBanner = (ReplyTemplateAiL10n.format("studio.ai_status.saved_generated", localeCode: locale, saved.title), false)
    }

    func applyAiVariantTemplate(_ result: ReplyTemplateAiVariantResult, saveAsNew: Bool) async {
        if !saveAsNew {
            draftTitle = result.translatedTitle
            draftBody = result.translatedBody
            draftTagsText = mergeLanguageTag(result.languageTag, into: parsedTags()).joined(separator: ", ")
            statusBanner = (
                ReplyTemplateAiL10n.format("studio.ai_status.replaced_variant", localeCode: locale, result.targetLanguage.nativeName),
                false
            )
            return
        }

        let sourceMeta = selectedId.map { studioStore.metadata(for: $0) }
        let inheritedCategory = sourceMeta?.category ?? draftCategory
        let inheritedFavorite = sourceMeta?.isFavorite ?? draftFavorite
        let mergedTags = mergeLanguageTag(result.languageTag, into: sourceMeta?.customTags ?? parsedTags())
        let uniqueShortcut = ReplyTemplateAiEngine.suggestVariantShortcut(
            baseShortcut: result.suggestedShortcut.isEmpty ? draftShortcut : result.suggestedShortcut,
            targetLanguage: result.targetLanguage,
            existing: allTemplates
        )

        let res = await persistTemplate(id: "", title: result.translatedTitle, shortcut: uniqueShortcut, body: result.translatedBody)
        guard let saved = res.template else {
            statusBanner = (l("studio.error.save_failed"), true)
            return
        }

        studioStore.upsertMetadata(
            ReplyTemplateMetadata(templateId: saved.id, category: inheritedCategory, isFavorite: inheritedFavorite, customTags: mergedTags)
        )
        selectTemplate(saved)
        statusBanner = (
            ReplyTemplateAiL10n.format("studio.ai_status.saved_variant", localeCode: locale, saved.title, saved.shortcut),
            false
        )
    }

    func applyAiRewrittenBody(_ result: ReplyTemplateAiRewriteResult) {
        draftBody = result.rewrittenBody
        let toneName = result.tone.localizedTitle(localeCode: locale)
        statusBanner = (ReplyTemplateAiL10n.format("studio.ai_status.applied_rewrite", localeCode: locale, toneName), false)
    }

    private func mergeLanguageTag(_ tag: String, into existing: [String]) -> [String] {
        var filtered = existing.filter { !$0.lowercased().hasPrefix("lang:") }
        if !filtered.contains(where: { $0.caseInsensitiveCompare(tag) == .orderedSame }) {
            filtered.append(tag)
        }
        return filtered
    }
}

// MARK: - AI Execution Runner (Responses API + SQLite Cache + Demo Fallback)

@MainActor
enum ReplyTemplateAiLabService {
    static func generate(
        store: AppStore,
        prompt: String,
        language: ReplyTemplateAiLanguage,
        tone: ReplyTemplateAiTone,
        includeVariables: Bool,
        existingTemplates: [ReplyTemplate]
    ) async throws -> ReplyTemplateAiGeneratedResult {
        let isAiLive = store.settings.ai.enabled
        let isDemo = store.isDemoMode || store.launchDemoMode
        if !isAiLive && isDemo {
            return ReplyTemplateAiEngine.demoGenerate(
                prompt: prompt,
                language: language,
                tone: tone,
                includeVariables: includeVariables
            )
        }

        do {
            if let anchorId = store.selectedMessageId ?? store.messages.first?.id {
                let instruction = ReplyTemplateAiEngine.buildGenerateInstruction(
                    prompt: prompt,
                    language: language,
                    tone: tone,
                    includeVariables: includeVariables
                )
                let drafted = try await store.client.aiDraftReply(
                    messageId: anchorId,
                    instruction: instruction,
                    outputLanguage: language.rawValue
                )
                return ReplyTemplateAiEngine.parseGeneratedResponse(
                    drafted.body,
                    fallbackPrompt: prompt,
                    language: language,
                    tone: tone
                )
            }
            let scaffold = ReplyTemplateAiEngine.demoGenerate(
                prompt: prompt,
                language: .en,
                tone: tone,
                includeVariables: includeVariables
            )
            let payload = ReplyTemplateAiEngine.buildSegmentedTranslationPayload(title: scaffold.title, body: scaffold.body)
            let translated = try await store.client.aiTranslateText(
                subject: payload.maskedTitle,
                body: payload.segmentedBody,
                targetLanguage: language.rawValue
            )
            let parsed = ReplyTemplateAiEngine.parseSegmentedTranslationResult(
                translated,
                mapping: payload.mapping,
                fallbackTitle: scaffold.title
            )
            return ReplyTemplateAiGeneratedResult(
                title: parsed.title,
                shortcut: ReplyTemplateAiEngine.ensureUniqueShortcut(scaffold.shortcut, existing: existingTemplates),
                category: scaffold.category,
                body: parsed.body,
                variables: ReplyTemplateAiEngine.extractVariables(from: parsed.body),
                language: language,
                tone: tone,
                isDemoFallback: false
            )
        } catch {
            if isDemo && AiBriefingHelper.isNotConfiguredError(error.localizedDescription) {
                return ReplyTemplateAiEngine.demoGenerate(
                    prompt: prompt,
                    language: language,
                    tone: tone,
                    includeVariables: includeVariables
                )
            }
            throw error
        }
    }

    static func translateVariant(
        store: AppStore,
        title: String,
        shortcut: String,
        body: String,
        targetLanguage: ReplyTemplateAiLanguage,
        existingTemplates: [ReplyTemplate],
        localeCode: String
    ) async throws -> (result: ReplyTemplateAiVariantResult, fromCache: Bool) {
        let isAiLive = store.settings.ai.enabled
        let isDemo = store.isDemoMode || store.launchDemoMode
        if !isAiLive && isDemo {
            let demo = ReplyTemplateAiEngine.demoTranslateVariant(
                sourceTitle: title,
                sourceBody: body,
                baseShortcut: shortcut,
                targetLanguage: targetLanguage,
                existingTemplates: existingTemplates
            )
            return (demo, false)
        }

        let cacheKey = ReplyTemplateAiEngine.variantCacheKey(title: title, body: body, targetLanguage: targetLanguage)
        if let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           var cached = ReplyTemplateAiEngine.decodeVariantResult(from: cachedJson) {
            cached.suggestedShortcut = ReplyTemplateAiEngine.suggestVariantShortcut(
                baseShortcut: shortcut,
                targetLanguage: targetLanguage,
                existing: existingTemplates
            )
            return (cached, true)
        }

        do {
            let payload = ReplyTemplateAiEngine.buildSegmentedTranslationPayload(title: title, body: body)
            let translated = try await store.client.aiTranslateText(
                subject: payload.maskedTitle,
                body: payload.segmentedBody,
                targetLanguage: targetLanguage.rawValue
            )
            let parsed = ReplyTemplateAiEngine.parseSegmentedTranslationResult(
                translated,
                mapping: payload.mapping,
                fallbackTitle: title
            )
            let audit = ReplyTemplateAiEngine.auditVariables(source: "\(title)\n\(body)", output: "\(parsed.title)\n\(parsed.body)")
            let variant = ReplyTemplateAiVariantResult(
                sourceTitle: title,
                sourceBody: body,
                translatedTitle: parsed.title,
                translatedBody: parsed.body,
                suggestedShortcut: ReplyTemplateAiEngine.suggestVariantShortcut(
                    baseShortcut: shortcut,
                    targetLanguage: targetLanguage,
                    existing: existingTemplates
                ),
                targetLanguage: targetLanguage,
                languageTag: targetLanguage.languageTag,
                variableAudit: audit,
                culturalNote: targetLanguage.culturalRegisterNote(localeCode: localeCode),
                isDemoFallback: false
            )
            if let encoded = ReplyTemplateAiEngine.encodeVariantResult(variant) {
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
            return (variant, false)
        } catch {
            if isDemo && AiBriefingHelper.isNotConfiguredError(error.localizedDescription) {
                let demo = ReplyTemplateAiEngine.demoTranslateVariant(
                    sourceTitle: title,
                    sourceBody: body,
                    baseShortcut: shortcut,
                    targetLanguage: targetLanguage,
                    existingTemplates: existingTemplates
                )
                return (demo, false)
            }
            throw error
        }
    }

    static func rewriteTone(
        store: AppStore,
        sourceTitle: String,
        body: String,
        tone: ReplyTemplateAiTone
    ) async throws -> ReplyTemplateAiRewriteResult {
        let isAiLive = store.settings.ai.enabled
        let isDemo = store.isDemoMode || store.launchDemoMode
        if !isAiLive && isDemo {
            return ReplyTemplateAiEngine.demoRewriteTone(originalBody: body, tone: tone)
        }

        do {
            if let anchorId = store.selectedMessageId ?? store.messages.first?.id {
                let vars = ReplyTemplateAiEngine.extractVariables(from: body)
                let instruction = ReplyTemplateAiEngine.buildRewriteInstruction(body: body, tone: tone, variables: vars)
                let drafted = try await store.client.aiDraftReply(
                    messageId: anchorId,
                    instruction: instruction,
                    outputLanguage: nil
                )
                return ReplyTemplateAiEngine.parseRewriteResponse(drafted.body, originalBody: body, tone: tone)
            }
            let local = ReplyTemplateAiEngine.demoRewriteTone(originalBody: body, tone: tone)
            let detectedLang: ReplyTemplateAiLanguage = body.unicodeScalars.contains(where: { (0x4E00...0x9FFF).contains($0.value) }) ? .zhCN : .en
            let payload = ReplyTemplateAiEngine.buildSegmentedTranslationPayload(title: sourceTitle, body: local.rewrittenBody)
            let translated = try await store.client.aiTranslateText(
                subject: payload.maskedTitle,
                body: payload.segmentedBody,
                targetLanguage: detectedLang.rawValue
            )
            let parsed = ReplyTemplateAiEngine.parseSegmentedTranslationResult(
                translated,
                mapping: payload.mapping,
                fallbackTitle: sourceTitle
            )
            let audit = ReplyTemplateAiEngine.auditVariables(source: body, output: parsed.body)
            return ReplyTemplateAiRewriteResult(
                originalBody: body,
                rewrittenBody: parsed.body,
                tone: tone,
                variableAudit: audit,
                deltaCharacters: parsed.body.count - body.count,
                isDemoFallback: false
            )
        } catch {
            if isDemo && AiBriefingHelper.isNotConfiguredError(error.localizedDescription) {
                return ReplyTemplateAiEngine.demoRewriteTone(originalBody: body, tone: tone)
            }
            throw error
        }
    }
}
