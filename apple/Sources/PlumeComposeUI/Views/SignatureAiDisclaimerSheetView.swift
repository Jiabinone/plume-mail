import AppKit
import PlumeAppCore
import PlumeClient
import PlumeComposeKit
import PlumeModels
import SwiftUI

/// 720×520 Atelier modal sheet for drafting single-language or bilingual legal,
/// NDA, GDPR, financial, and eco/security email signature disclaimers.
struct SignatureAiDisclaimerSheetView: View {
    @Bindable var store: AppStore
    let activeProfileTitle: String?
    let defaultEntityName: String
    let initialLanguage: TranslationTargetLanguage
    let isDemoActive: Bool
    let localeCode: String
    let onAppendDisclaimer: (String) -> Void
    let onOpenAiSettings: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette

    @State private var selectedKind: SignatureAiDisclaimerKind = .standardCorporate
    @State private var targetLanguage: TranslationTargetLanguage
    @State private var isBilingual: Bool = true
    @State private var entityName: String
    @State private var result: SignatureAiDisclaimerResult? = nil
    @State private var editedDisclaimer: String = ""
    @State private var isGenerating: Bool = false
    @State private var errorMessage: String? = nil
    @State private var copied: Bool = false
    @State private var activeTask: Task<Void, Never>? = nil
    @State private var copyResetTask: Task<Void, Never>? = nil

    init(
        store: AppStore,
        activeProfileTitle: String?,
        defaultEntityName: String,
        initialLanguage: TranslationTargetLanguage,
        isDemoActive: Bool,
        localeCode: String,
        onAppendDisclaimer: @escaping (String) -> Void,
        onOpenAiSettings: @escaping () -> Void
    ) {
        self.store = store
        self.activeProfileTitle = activeProfileTitle
        self.defaultEntityName = defaultEntityName
        self.initialLanguage = initialLanguage
        self.isDemoActive = isDemoActive
        self.localeCode = localeCode
        self.onAppendDisclaimer = onAppendDisclaimer
        self.onOpenAiSettings = onOpenAiSettings
        _targetLanguage = State(initialValue: initialLanguage)
        _entityName = State(initialValue: defaultEntityName)
    }

    private var isAiLive: Bool { store.settings.ai.enabled }

    private var entityPreservedLive: Bool {
        SignatureAiLocalizerEngine.verifyEntityPreserved(
            entityName: entityName,
            in: editedDisclaimer
        )
    }

    private func l(_ key: String) -> String {
        SignatureAiLocalizerL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        let localeId = localeCode.lowercased().hasPrefix("zh") ? "zh_Hans" : "en"
        return String(format: l(key), locale: Locale(identifier: localeId), arguments: args)
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Rectangle().fill(palette.borderSubtle).frame(height: 1)

            HStack(spacing: 0) {
                configurationColumn
                    .frame(width: 280)
                    .background(palette.canvasList.opacity(0.65))

                Rectangle().fill(palette.borderSubtle).frame(width: 1)

                previewColumn
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(palette.canvasDetail)
            }

            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            footerBar
        }
        .frame(width: 720, height: 520)
        .background(palette.canvasDetail)
        .onAppear {
            if result == nil {
                triggerGeneration(forceRefresh: false)
            }
        }
        .onDisappear {
            activeTask?.cancel()
            copyResetTask?.cancel()
        }
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "checkmark.shield.fill")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(l("sig_ai.disclaimer.title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                Text(l("sig_ai.disclaimer.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            if let result, result.fromCache {
                badge(l("sig_ai.badge.cached"), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
            } else {
                badge(
                    isAiLive ? l("sig_ai.badge.live") : (isDemoActive ? l("sig_ai.badge.demo") : l("sig_ai.badge.scaffold")),
                    fg: isAiLive ? palette.accentSuccess : palette.accentAi,
                    bg: isAiLive ? palette.accentSuccessSoft : palette.accentAiSoft
                )
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasList)
    }

    // MARK: - Left Column: Presets & Options

    private var configurationColumn: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                if !isAiLive && !isDemoActive {
                    let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    HStack(spacing: 6) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(palette.accentWarning)
                        Text(l("sig_ai.disabled.title"))
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkPrimary)
                        Spacer(minLength: 4)
                        Button(l("sig_ai.disabled.open_settings")) {
                            onOpenAiSettings()
                            openSettings()
                        }
                        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    }
                    .padding(8)
                    .background(shape.fill(palette.accentWarningSoft.opacity(0.6)))
                    .overlay(shape.strokeBorder(palette.accentWarning.opacity(0.32), lineWidth: 1))
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text(l("sig_ai.disclaimer.presets_label"))
                        .plumeFont(PlumeTypography.sectionHeader)
                        .foregroundStyle(palette.inkSecondary)

                    ForEach(SignatureAiDisclaimerKind.allCases) { kind in
                        presetRow(kind)
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        Text(l("sig_ai.disclaimer.lang_label"))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                        Spacer()
                        Picker("", selection: $targetLanguage) {
                            ForEach(TranslationTargetLanguage.allCases) { lang in
                                Text("\(lang.sigAiShortCode) · \(lang.nativeName)").tag(lang)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .controlSize(.small)
                    }

                    Toggle(isOn: $isBilingual) {
                        Text(l("sig_ai.disclaimer.bilingual_toggle"))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkPrimary)
                    }
                    .toggleStyle(.switch)
                    .controlSize(.small)

                    VStack(alignment: .leading, spacing: 4) {
                        Text(l("sig_ai.disclaimer.entity_label"))
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkSecondary)

                        TextField(l("sig_ai.disclaimer.entity_placeholder"), text: $entityName)
                            .textFieldStyle(.plain)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkPrimary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 6)
                            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                    }
                }

                HStack(spacing: 6) {
                    Button {
                        triggerGeneration(forceRefresh: false)
                    } label: {
                        HStack(spacing: 5) {
                            if isGenerating {
                                ProgressView().controlSize(.mini)
                            } else {
                                Image(systemName: "wand.and.stars").font(.system(size: 11, weight: .semibold))
                            }
                            Text(isGenerating ? l("sig_ai.disclaimer.generating") : l("sig_ai.disclaimer.generate"))
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                    .disabled(isGenerating)

                    if result != nil {
                        Button {
                            triggerGeneration(forceRefresh: true)
                        } label: {
                            Image(systemName: "arrow.clockwise").font(.system(size: 11, weight: .semibold))
                        }
                        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                        .disabled(isGenerating)
                        .help(l("sig_ai.disclaimer.regenerate"))
                    }
                }
            }
            .padding(PlumeMetrics.space3)
        }
    }

    private func presetRow(_ kind: SignatureAiDisclaimerKind) -> some View {
        let isSelected = selectedKind == kind
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
        return Button {
            selectedKind = kind
            if !isAiLive || isDemoActive {
                triggerGeneration(forceRefresh: false)
            }
        } label: {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: kind.systemImage)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(isSelected ? palette.accentAi : palette.inkSecondary)
                    .frame(width: 16)
                    .padding(.top, 1)

                VStack(alignment: .leading, spacing: 2) {
                    Text(kind.localizedTitle(localeCode: localeCode))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(isSelected ? .semibold : .medium)
                        .foregroundStyle(palette.inkPrimary)
                    Text(kind.localizedSubtitle(localeCode: localeCode))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(2)
                }
                Spacer(minLength: 2)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 7)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(shape.fill(isSelected ? palette.accentAiSoft : palette.surfaceCard))
            .overlay(
                shape.strokeBorder(
                    isSelected ? palette.accentAi.opacity(0.45) : palette.borderSubtle,
                    lineWidth: 1
                )
            )
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.985))
        .focusEffectDisabled()
    }

    // MARK: - Right Column: Editable Disclaimer & Back-Translation

    private var previewColumn: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            if let errorMessage, !errorMessage.isEmpty {
                let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(palette.accentDanger)
                    Text(errorMessage)
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkPrimary)
                }
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(shape.fill(palette.accentDangerSoft.opacity(0.75)))
                .overlay(shape.strokeBorder(palette.accentDanger.opacity(0.32), lineWidth: 1))
            }

            // Header + Entity Guard pill
            HStack(spacing: 8) {
                Text(l("sig_ai.disclaimer.preview_label"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkSecondary)
                Spacer()
                if !entityName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    badge(
                        entityPreservedLive ? l("sig_ai.disclaimer.entity_verified") : l("sig_ai.disclaimer.entity_missing"),
                        fg: entityPreservedLive ? palette.accentSuccess : palette.accentWarning,
                        bg: entityPreservedLive ? palette.accentSuccessSoft : palette.accentWarningSoft
                    )
                }
            }

            TextEditor(text: $editedDisclaimer)
                .font(.system(size: 12))
                .foregroundStyle(palette.inkPrimary)
                .scrollContentBackground(.hidden)
                .padding(8)
                .frame(maxWidth: .infinity, minHeight: 165, maxHeight: .infinity)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))

            if let back = result?.backTranslationText, !back.isEmpty {
                VStack(alignment: .leading, spacing: 5) {
                    Label(l("sig_ai.disclaimer.back_translation_label"), systemImage: "arrow.left.arrow.right")
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkSecondary)

                    ScrollView {
                        Text(back)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxHeight: 92)
                    .padding(8)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                }
            }
        }
        .padding(PlumeMetrics.space4)
    }

    // MARK: - Footer

    private var footerBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            if let title = activeProfileTitle {
                let displayTitle = title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    ? SignatureStudioL10n.string("sig.sidebar.untitled", localeCode: localeCode)
                    : title
                Text(lf("sig_ai.disclaimer.active_target_fmt", displayTitle))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            } else {
                Text(l("sig_ai.disclaimer.no_profile_hint"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            Button {
                copyDisclaimerToPasteboard()
            } label: {
                Label(
                    copied ? l("sig_ai.disclaimer.copied") : l("sig_ai.disclaimer.copy"),
                    systemImage: copied ? "checkmark" : "doc.on.doc"
                )
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(editedDisclaimer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

            Button(l("sig_ai.disclaimer.close")) {
                dismiss()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .keyboardShortcut(.escape, modifiers: [])

            Button(l("sig_ai.disclaimer.append_cta")) {
                let trimmed = editedDisclaimer.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty else { return }
                onAppendDisclaimer(trimmed)
                dismiss()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .disabled(activeProfileTitle == nil || editedDisclaimer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasList)
    }

    // MARK: - Generation & Pasteboard

    private func triggerGeneration(forceRefresh: Bool) {
        activeTask?.cancel()
        activeTask = Task {
            await runDisclaimerGeneration(forceRefresh: forceRefresh)
        }
    }

    private func runDisclaimerGeneration(forceRefresh: Bool) async {
        let kind = selectedKind
        let lang = targetLanguage
        let bilingual = isBilingual
        let entity = entityName.trimmingCharacters(in: .whitespacesAndNewlines)

        errorMessage = nil
        isGenerating = true
        defer { isGenerating = false }

        let cacheKey = SignatureAiLocalizerEngine.disclaimerCacheKey(
            kind: kind,
            targetLanguage: lang,
            isBilingual: bilingual,
            entityName: entity
        )

        if !forceRefresh && !isDemoActive,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           var cached = SignatureAiLocalizerEngine.decodeCachedDisclaimer(from: cachedJson),
           !(isAiLive && (cached.isDemo || cached.isHeuristicFallback)) {
            guard !Task.isCancelled else { return }
            cached.fromCache = true
            result = cached
            editedDisclaimer = cached.disclaimerText
            return
        }

        if !isAiLive {
            let local = SignatureAiLocalizerEngine.demoDisclaimer(
                kind: kind,
                targetLanguage: lang,
                isBilingual: bilingual,
                entityName: entity,
                uiLocaleCode: localeCode,
                isDemo: isDemoActive
            )
            guard !Task.isCancelled else { return }
            result = local
            editedDisclaimer = local.disclaimerText
            return
        }

        do {
            let generated = try await executeLiveDisclaimerGeneration(
                kind: kind,
                targetLanguage: lang,
                isBilingual: bilingual,
                entityName: entity
            )
            guard !Task.isCancelled else { return }
            result = generated
            editedDisclaimer = generated.disclaimerText
            if !isDemoActive,
               let encoded = SignatureAiLocalizerEngine.encodeCachedDisclaimer(generated) {
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
        } catch {
            guard !Task.isCancelled else { return }
            if isDemoActive && AiBriefingHelper.isNotConfiguredError(error.localizedDescription) {
                let demo = SignatureAiLocalizerEngine.demoDisclaimer(
                    kind: kind,
                    targetLanguage: lang,
                    isBilingual: bilingual,
                    entityName: entity,
                    uiLocaleCode: localeCode,
                    isDemo: true
                )
                result = demo
                editedDisclaimer = demo.disclaimerText
            } else {
                errorMessage = lf("sig_ai.error.request_fmt", error.localizedDescription)
            }
        }
    }

    private func executeLiveDisclaimerGeneration(
        kind: SignatureAiDisclaimerKind,
        targetLanguage: TranslationTargetLanguage,
        isBilingual: Bool,
        entityName: String
    ) async throws -> SignatureAiDisclaimerResult {
        if let anchorId = store.selectedMessageId ?? store.messages.first?.id {
            let prompt = SignatureAiLocalizerEngine.buildDisclaimerPrompt(
                kind: kind,
                targetLanguage: targetLanguage,
                isBilingual: isBilingual,
                entityName: entityName,
                uiLocaleCode: localeCode
            )
            let drafted = try await store.client.aiDraftReply(
                messageId: anchorId,
                instruction: prompt,
                outputLanguage: targetLanguage.aiLanguageCode
            )
            return SignatureAiLocalizerEngine.parseDisclaimerResponse(
                raw: drafted.body,
                kind: kind,
                targetLanguage: targetLanguage,
                isBilingual: isBilingual,
                entityName: entityName,
                uiLocaleCode: localeCode
            )
        }

        // Empty-mailbox fallback: translate deterministic English scaffold via aiTranslateText
        let scaffold = SignatureAiLocalizerEngine.demoDisclaimer(
            kind: kind,
            targetLanguage: targetLanguage,
            isBilingual: isBilingual,
            entityName: entityName,
            uiLocaleCode: localeCode,
            isDemo: false
        )
        let translated = try await store.client.aiTranslateText(
            subject: kind.localizedTitle(localeCode: "en"),
            body: scaffold.disclaimerText,
            targetLanguage: targetLanguage.aiLanguageCode
        )
        let body = translated.translatedBody.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalCopy = body.isEmpty ? scaffold.disclaimerText : body
        return SignatureAiDisclaimerResult(
            kind: kind,
            targetLanguage: targetLanguage,
            isBilingual: isBilingual,
            disclaimerText: finalCopy,
            backTranslationText: scaffold.backTranslationText,
            entityPreserved: SignatureAiLocalizerEngine.verifyEntityPreserved(entityName: entityName, in: finalCopy),
            generatedAt: Date(),
            fromCache: false,
            isDemo: false,
            isHeuristicFallback: false
        )
    }

    private func copyDisclaimerToPasteboard() {
        let trimmed = editedDisclaimer.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(trimmed, forType: .string)
        copied = true
        copyResetTask?.cancel()
        copyResetTask = Task {
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            copied = false
        }
    }

    private func badge(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(fg)
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(Capsule().fill(bg))
            .lineLimit(1)
    }
}
