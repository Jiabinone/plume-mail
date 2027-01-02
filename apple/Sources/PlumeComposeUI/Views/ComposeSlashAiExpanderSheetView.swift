import AppKit
import PlumeAppCore
import PlumeClient
import PlumeComposeKit
import PlumeModels
import SwiftUI

/// Plume Atelier 780x560 Bilingual Snippet Expander & Context Variable Auto-Filler Studio.
package struct ComposeSlashAiExpanderSheetView: View {
    package let store: AppStore?
    package let templates: [ReplyTemplate]
    package let templateContext: ReplyTemplateRenderer.Context
    package let detectedTargetLanguage: TranslationTargetLanguage
    package let initialPrompt: String
    package let initialTemplate: ReplyTemplate?
    package let localeCode: String
    package let isDemoActive: Bool
    package let onInsertText: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var sourceMode: ComposeSlashAiSourceMode
    @State private var promptText: String
    @State private var selectedTemplateId: String
    @State private var targetChoice: ComposeSlashAiTargetLanguage = .auto
    @State private var selectedTone: ComposeSlashAiTone = .executive
    @State private var variableValues: [String: String] = [:]
    @State private var variableSuggestions: [String: ComposeSlashVariableSuggestion] = [:]

    @State private var result: ComposeSlashAiExpansionResult? = nil
    @State private var editedTargetText: String = ""
    @State private var backTranslationText: String = ""
    @State private var isLoading: Bool = false
    @State private var isBackTranslating: Bool = false
    @State private var isAutofillingVars: Bool = false
    @State private var errorMessage: String? = nil
    @State private var copiedFeedback: Bool = false
    @State private var generationTask: Task<Void, Never>? = nil
    @State private var copyTask: Task<Void, Never>? = nil

    package init(
        store: AppStore?,
        templates: [ReplyTemplate],
        templateContext: ReplyTemplateRenderer.Context,
        detectedTargetLanguage: TranslationTargetLanguage,
        initialPrompt: String,
        initialTemplate: ReplyTemplate?,
        localeCode: String,
        isDemoActive: Bool,
        onInsertText: @escaping (String) -> Void
    ) {
        self.store = store
        self.templates = templates
        self.templateContext = templateContext
        self.detectedTargetLanguage = detectedTargetLanguage
        self.initialPrompt = initialPrompt
        self.initialTemplate = initialTemplate
        self.localeCode = localeCode
        self.isDemoActive = isDemoActive
        self.onInsertText = onInsertText
        _sourceMode = State(initialValue: initialTemplate != nil ? .template : .freeform)
        _promptText = State(initialValue: initialPrompt)
        _selectedTemplateId = State(initialValue: initialTemplate?.id ?? templates.first?.id ?? "")
    }

    private var isAiEnabled: Bool { store?.settings.ai.enabled ?? false }
    private var isLocalEndpoint: Bool { store?.settings.ai.isLocalEndpoint ?? false }
    private var endpointHost: String { store?.settings.ai.endpointDisplayHost ?? "AI" }
    private var isCloudBlockedByPrivacy: Bool {
        (store?.composeTranslateLocalOnly ?? false) && isAiEnabled && !isLocalEndpoint
    }
    private var resolvedTarget: TranslationTargetLanguage {
        targetChoice.resolvedTarget(detected: detectedTargetLanguage, fallbackLocale: localeCode)
    }
    private var activeTemplate: ReplyTemplate? {
        templates.first(where: { $0.id == selectedTemplateId }) ?? templates.first
    }
    private var templateRenderedWithBuiltIns: String {
        guard let template = activeTemplate else { return "" }
        return ReplyTemplateRenderer.render(body: template.body, context: templateContext)
    }
    private var templateCustomKeys: [String] {
        ComposeSnippetEngine.extractCustomPlaceholders(from: templateRenderedWithBuiltIns)
    }
    private var effectiveSourceText: String {
        switch sourceMode {
        case .freeform:
            return promptText.trimmingCharacters(in: .whitespacesAndNewlines)
        case .template:
            return ComposeSnippetEngine.substitutePlaceholders(in: templateRenderedWithBuiltIns, values: variableValues)
        }
    }
    private var liveFactGuard: ComposeSlashAiFactGuard {
        var sources = [effectiveSourceText]
        for key in templateCustomKeys {
            if let val = variableValues[key]?.trimmingCharacters(in: .whitespacesAndNewlines), !val.isEmpty {
                sources.append(val)
            }
        }
        return ComposeSlashAiEngine.verifyFacts(sourceTexts: sources, generatedText: editedTargetText)
    }

    private func l(_ key: String) -> String { ComposeSlashAiL10n.string(key, localeCode: localeCode) }
    private func lf(_ key: String, _ args: CVarArg...) -> String {
        let template = ComposeSlashAiL10n.string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)
            sourceAndControlsArea
            Divider().overlay(palette.borderSubtle)

            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    statusBanners
                    verificationDeck
                }
                .padding(PlumeMetrics.space4)
            }
            .background(palette.canvasDetail)

            SettingsFooterBar { footerContent }
        }
        .frame(width: 780, height: 560)
        .background(palette.canvasDetail)
        .task {
            TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
            refreshTemplateVariableAutofill()
            if !effectiveSourceText.isEmpty { triggerExpansion(forceRefresh: false) }
        }
        .onChange(of: selectedTemplateId) { _, _ in
            refreshTemplateVariableAutofill()
            if sourceMode == .template && !effectiveSourceText.isEmpty { triggerExpansion(forceRefresh: false) }
        }
        .onChange(of: targetChoice) { _, _ in
            if !effectiveSourceText.isEmpty { triggerExpansion(forceRefresh: false) }
        }
        .onChange(of: selectedTone) { _, _ in
            if !effectiveSourceText.isEmpty { triggerExpansion(forceRefresh: false) }
        }
        .onDisappear {
            generationTask?.cancel(); generationTask = nil
            copyTask?.cancel(); copyTask = nil
        }
    }

    // MARK: - Header & Controls

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space2 + 2) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.24), lineWidth: 1)
                Image(systemName: "wand.and.sparkles").font(.system(size: 13.5, weight: .semibold)).foregroundStyle(palette.accentAi)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(l("compose.slash.ai.sheet.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary).lineLimit(1)
                Text(l("compose.slash.ai.sheet.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)
            glossaryPill
            modeStatusPill

            Button(l("compose.slash.ai.sheet.done")) { dismiss() }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .focusEffectDisabled()
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasList)
    }

    private var glossaryPill: some View {
        let count = TranslationGlossaryStore.shared.enabledCount
        let label = count > 0 ? lf("compose.slash.ai.badge.glossary_locked_fmt", Int64(count)) : l("compose.slash.ai.badge.glossary_none")
        return HStack(spacing: 4) {
            Image(systemName: count > 0 ? "lock.doc" : "doc.text").font(.system(size: 10, weight: .semibold))
            Text(label)
        }
        .plumeFont(PlumeTypography.timestamp).fontWeight(.semibold)
        .foregroundStyle(count > 0 ? palette.accentPrimary : palette.inkSecondary)
        .padding(.horizontal, 8).padding(.vertical, 3)
        .background(Capsule().fill(count > 0 ? palette.accentPrimarySoft : palette.surfaceSubtle))
    }

    @ViewBuilder
    private var modeStatusPill: some View {
        HStack(spacing: 4) {
            if result?.fromCache == true {
                pillBadge(l("compose.slash.ai.badge.cached"), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
            }
            if isAiEnabled && !isCloudBlockedByPrivacy {
                let text = isLocalEndpoint
                    ? lf("compose.slash.ai.badge.live_local_fmt", endpointHost)
                    : lf("compose.slash.ai.badge.live_cloud_fmt", endpointHost)
                pillBadge(text, fg: isLocalEndpoint ? palette.accentSuccess : palette.accentPrimary,
                          bg: isLocalEndpoint ? palette.accentSuccessSoft : palette.accentPrimarySoft)
            } else if isDemoActive {
                pillBadge(l("compose.slash.ai.badge.demo"), fg: palette.accentAi, bg: palette.accentAiSoft)
            } else {
                pillBadge(l("compose.slash.ai.badge.offline_fallback"), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
            }
        }
    }

    private var sourceAndControlsArea: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: PlumeMetrics.space2) {
                Picker("", selection: $sourceMode) {
                    ForEach(ComposeSlashAiSourceMode.allCases) { mode in
                        Text(mode.localizedTitle(localeCode: localeCode)).tag(mode)
                    }
                }
                .pickerStyle(.segmented).frame(width: 240)

                Spacer(minLength: PlumeMetrics.space2)

                Picker(l("compose.slash.ai.sheet.target_lang"), selection: $targetChoice) {
                    ForEach(ComposeSlashAiTargetLanguage.allCases) { choice in
                        Text(choice.localizedTitle(localeCode: localeCode)).tag(choice)
                    }
                }
                .labelsHidden().frame(width: 145)

                if targetChoice == .auto {
                    Text(lf("compose.slash.ai.sheet.resolved_fmt", detectedTargetLanguage.nativeName))
                        .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.accentPrimary)
                        .padding(.horizontal, 7).padding(.vertical, 3)
                        .background(Capsule().fill(palette.accentPrimarySoft))
                }

                Picker(l("compose.slash.ai.sheet.tone"), selection: $selectedTone) {
                    ForEach(ComposeSlashAiTone.allCases) { tone in
                        Text(tone.localizedTitle(localeCode: localeCode)).tag(tone)
                    }
                }
                .labelsHidden().frame(width: 110)

                Button { triggerExpansion(forceRefresh: true) } label: {
                    HStack(spacing: 4) {
                        if isLoading { ProgressView().controlSize(.mini) }
                        else { Image(systemName: "sparkles").font(.system(size: 10.5, weight: .semibold)) }
                        Text(isLoading ? l("compose.slash.ai.sheet.generating") : l("compose.slash.ai.sheet.generate"))
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .disabled(isLoading || effectiveSourceText.isEmpty)
            }

            if sourceMode == .freeform { freeformInputArea } else { templateInputArea }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasDetail)
    }

    private var freeformInputArea: some View {
        let intents = ComposeSlashAiEngine.quickIntents(localeCode: localeCode)
        return VStack(alignment: .leading, spacing: 6) {
            TextField(l("compose.slash.ai.sheet.freeform_placeholder"), text: $promptText, axis: .vertical)
                .textFieldStyle(.plain).plumeFont(PlumeTypography.body).foregroundStyle(palette.inkPrimary)
                .lineLimit(2...3).padding(.horizontal, 10).padding(.vertical, 7)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                .onSubmit { if !effectiveSourceText.isEmpty { triggerExpansion(forceRefresh: true) } }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(intents) { intent in
                        Button {
                            promptText = intent.prompt
                            triggerExpansion(forceRefresh: true)
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: intent.sfSymbol).font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.accentAi)
                                Text(intent.label).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                            }
                            .padding(.horizontal, 8).padding(.vertical, 3.5)
                            .background(Capsule().fill(palette.surfaceSubtle))
                            .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 0.75))
                        }
                        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97)).focusEffectDisabled()
                    }
                }
            }
        }
    }

    private var templateInputArea: some View {
        VStack(alignment: .leading, spacing: 8) {
            if templates.isEmpty {
                Text(l("compose.slash.ai.sheet.template_empty")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkTertiary)
            } else {
                HStack(spacing: PlumeMetrics.space2) {
                    Text(l("compose.slash.ai.sheet.template_picker")).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkSecondary)
                    Picker("", selection: $selectedTemplateId) {
                        ForEach(templates) { tpl in Text(tpl.title).tag(tpl.id) }
                    }
                    .labelsHidden().frame(maxWidth: 280)
                    Spacer(minLength: 0)
                    if !templateCustomKeys.isEmpty {
                        Button { Task { await runAiVariableAutofillInSheet() } } label: {
                            HStack(spacing: 4) {
                                if isAutofillingVars { ProgressView().controlSize(.mini) }
                                else { Image(systemName: "wand.and.stars").font(.system(size: 10.5, weight: .semibold)) }
                                Text(l("compose.slash.ai.action.autofill"))
                            }
                        }
                        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                        .disabled(isAutofillingVars)
                    }
                }

                if templateCustomKeys.isEmpty {
                    Text(l("compose.slash.ai.sheet.vars_none")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                } else {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(templateCustomKeys, id: \.self) { variableChipEditor(key: $0) }
                        }
                    }
                }
            }
        }
    }

    private func variableChipEditor(key: String) -> some View {
        let suggestion = variableSuggestions[key.lowercased()]
        let binding = Binding<String>(get: { variableValues[key] ?? "" }, set: { variableValues[key] = $0 })
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                Text("{{\(key)}}").plumeFont(PlumeTypography.keycap).foregroundStyle(palette.accentPrimary)
                if let suggestion {
                    Text(suggestion.confidence.localizedTitle(localeCode: localeCode))
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(suggestion.confidence == .high ? palette.accentSuccess : palette.accentAi)
                        .padding(.horizontal, 4.5).padding(.vertical, 1)
                        .background(Capsule().fill(suggestion.confidence == .high ? palette.accentSuccessSoft : palette.accentAiSoft))
                }
            }
            TextField(key, text: binding)
                .textFieldStyle(.plain).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary)
                .frame(width: 136).padding(.horizontal, 7).padding(.vertical, 4)
                .background(shape.fill(palette.surfaceSubtle)).overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
        .help(suggestion?.sourceExcerpt ?? key)
    }

    // MARK: - Verification Deck & Banners

    @ViewBuilder
    private var statusBanners: some View {
        if isCloudBlockedByPrivacy {
            bannerView(icon: "lock.shield", tint: palette.accentWarning, bg: palette.accentWarningSoft,
                       title: l("compose.slash.ai.banner.privacy_title"), subtitle: l("compose.slash.ai.banner.privacy_subtitle"))
        } else if !isAiEnabled && !isDemoActive {
            bannerView(icon: "sparkles.rectangle.stack", tint: palette.accentWarning, bg: palette.accentWarningSoft,
                       title: l("compose.slash.ai.banner.disabled_title"), subtitle: l("compose.slash.ai.banner.disabled_subtitle"))
        }

        if let errorMessage, !errorMessage.isEmpty {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 11.5)).foregroundStyle(palette.accentDanger)
                Text(errorMessage).plumeFont(PlumeTypography.caption).foregroundStyle(palette.accentDanger).lineLimit(2)
                Spacer()
            }
            .padding(.horizontal, 10).padding(.vertical, 7)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentDangerSoft))
        }
    }

    private func bannerView(icon: String, tint: Color, bg: Color, title: String, subtitle: String) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return HStack(spacing: PlumeMetrics.space3) {
            Image(systemName: icon).font(.system(size: 15, weight: .semibold)).foregroundStyle(tint)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).plumeFont(PlumeTypography.callout).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                Text(subtitle).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
            }
            Spacer(minLength: PlumeMetrics.space2)
            if store != nil {
                Button(l("compose.slash.ai.banner.open_settings")) {
                    store?.selectedSettingsTab = .ai; dismiss(); openSettings()
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            }
        }
        .padding(PlumeMetrics.space3).background(shape.fill(bg.opacity(0.65))).overlay(shape.strokeBorder(tint.opacity(0.32), lineWidth: 1))
    }

    private var verificationDeck: some View {
        let cardShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        let guardInfo = liveFactGuard

        return HStack(alignment: .top, spacing: PlumeMetrics.space3) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(l("compose.slash.ai.deck.target_title")).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                    Spacer()
                    pillBadge(resolvedTarget.nativeName, fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                    Text(lf("compose.slash.ai.deck.char_fmt", Int64(editedTargetText.count)))
                        .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                }

                TextEditor(text: $editedTargetText)
                    .font(PlumeTypography.body.font).foregroundStyle(palette.inkPrimary).scrollContentBackground(.hidden)
                    .padding(6).frame(minHeight: 168, maxHeight: 230)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
            .padding(PlumeMetrics.space3).frame(maxWidth: .infinity)
            .background(cardShape.fill(palette.surfaceCard)).overlay(cardShape.strokeBorder(palette.borderSubtle, lineWidth: 1))

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Image(systemName: "arrow.triangle.2.circlepath").font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.accentAi)
                    Text(l("compose.slash.ai.deck.back_title")).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                    Spacer()
                    Button { Task { await refreshBackTranslation() } } label: {
                        HStack(spacing: 3) {
                            if isBackTranslating { ProgressView().controlSize(.mini) }
                            else { Image(systemName: "arrow.clockwise").font(.system(size: 10, weight: .semibold)) }
                            Text(l("compose.slash.ai.deck.back_refresh"))
                        }
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    .disabled(isBackTranslating || editedTargetText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }

                factGuardPill(guardInfo)

                ScrollView(.vertical, showsIndicators: true) {
                    if isBackTranslating {
                        HStack(spacing: 6) {
                            ProgressView().controlSize(.mini)
                            Text(l("compose.slash.ai.deck.back_loading")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading).padding(8)
                    } else if !backTranslationText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Text(backTranslationText).plumeFont(PlumeTypography.body).foregroundStyle(palette.inkPrimary)
                            .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(8)
                    } else {
                        Text(l("compose.slash.ai.deck.back_same_lang")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkTertiary)
                            .frame(maxWidth: .infinity, alignment: .leading).padding(8)
                    }
                }
                .frame(minHeight: 134, maxHeight: 196)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
            .padding(PlumeMetrics.space3).frame(maxWidth: .infinity)
            .background(cardShape.fill(palette.surfaceCard)).overlay(cardShape.strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
    }

    private func factGuardPill(_ info: ComposeSlashAiFactGuard) -> some View {
        let label: String = if info.sourceFacts.isEmpty { l("compose.slash.ai.fact.none") }
        else if info.isVerified { lf("compose.slash.ai.fact.verified_count_fmt", Int64(info.preservedFacts.count), Int64(info.sourceFacts.count)) }
        else { lf("compose.slash.ai.fact.missing_fmt", info.missingFacts.joined(separator: ", ")) }
        let tint = info.isVerified ? palette.accentSuccess : palette.accentWarning
        let bg = info.isVerified ? palette.accentSuccessSoft : palette.accentWarningSoft
        return HStack(spacing: 5) {
            Image(systemName: info.isVerified ? "checkmark.shield.fill" : "exclamationmark.shield.fill").font(.system(size: 10.5, weight: .semibold))
            Text(label).lineLimit(1).truncationMode(.tail)
        }
        .plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(tint)
        .padding(.horizontal, 8).padding(.vertical, 3.5).background(Capsule().fill(bg))
    }

    private var footerContent: some View {
        let canInsert = !editedTargetText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "text.insert").font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.inkTertiary)
            Text(l("compose.slash.ai.footer.hint")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkTertiary).lineLimit(1)
            Spacer(minLength: PlumeMetrics.space2)

            if copiedFeedback {
                Label(l("compose.slash.ai.footer.copied"), systemImage: "checkmark.circle.fill")
                    .plumeFont(PlumeTypography.caption).foregroundStyle(palette.accentSuccess)
            }
            Button(l("compose.slash.ai.footer.copy")) { copyFormattedToPasteboard() }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: false)).disabled(!canInsert)
            Button(l("compose.slash.ai.insert.bilingual_stacked")) { insertWithMode(.bilingualStacked) }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: false)).disabled(!canInsert)
            Button { insertWithMode(.targetOnly) } label: {
                HStack(spacing: 5) {
                    Image(systemName: "checkmark.circle.fill").font(.system(size: 11.5, weight: .semibold))
                    Text(l("compose.slash.ai.insert.target_only"))
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: false)).disabled(!canInsert)
        }
    }

    // MARK: - Actions & Live AI Orchestration

    private func refreshTemplateVariableAutofill() {
        let keys = templateCustomKeys
        guard !keys.isEmpty else { return }
        let contextSuggestions = ComposeSlashAiEngine.suggestVariablesFromContext(
            keys: keys, templateContext: templateContext,
            subject: store?.composeState.subject ?? "", draftBody: store?.composeState.body ?? "",
            replyBody: store?.selectedDetail?.textBody
        )
        for item in contextSuggestions {
            variableSuggestions[item.key.lowercased()] = item
            if variableValues[item.key]?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true {
                variableValues[item.key] = item.suggestedValue
            }
        }
        if isDemoActive {
            let missing = keys.filter { variableValues[$0]?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true }
            for item in ComposeSlashAiEngine.demoVariableSuggestions(for: missing, localeCode: localeCode) {
                variableSuggestions[item.key.lowercased()] = item
                variableValues[item.key] = item.suggestedValue
            }
        }
    }

    @MainActor
    private func runAiVariableAutofillInSheet() async {
        refreshTemplateVariableAutofill()
        let missingKeys = templateCustomKeys.filter {
            variableValues[$0]?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true
        }
        guard !missingKeys.isEmpty, let store, isAiEnabled, !isCloudBlockedByPrivacy else { return }
        isAutofillingVars = true
        defer { isAutofillingVars = false }

        let prompt = ComposeSlashAiEngine.buildVariableAutofillPrompt(
            keys: missingKeys, subject: store.composeState.subject,
            draftBody: store.composeState.body, replyBody: store.selectedDetail?.textBody
        )
        if let res = try? await store.client.aiCompleteText(
            system: "Compose Slash Variable Autofill", prompt: prompt, scenario: "compose",
            outputLanguage: "en", responseFormat: "json", glossary: nil
        ) {
            for item in ComposeSlashAiEngine.parseVariableAutofillResponse(res.text, allowedKeys: missingKeys) {
                variableSuggestions[item.key.lowercased()] = item
                variableValues[item.key] = item.suggestedValue
            }
        }
    }

    private func triggerExpansion(forceRefresh: Bool) {
        generationTask?.cancel()
        generationTask = Task { await runExpansion(forceRefresh: forceRefresh) }
    }

    @MainActor
    private func runExpansion(forceRefresh: Bool) async {
        let source = effectiveSourceText
        guard !source.isEmpty else { return }

        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
        let glossaryParams = TranslationGlossaryStore.shared.rpcGlossaryParams
        let glossaryFp = TranslationGlossaryStore.shared.glossaryFingerprint
        let target = resolvedTarget
        let tone = selectedTone

        errorMessage = nil
        isLoading = true
        defer { isLoading = false }

        guard let store, isAiEnabled, !isCloudBlockedByPrivacy else {
            applyDemoExpansion(source: source, target: target, tone: tone, glossaryCount: glossaryParams.count)
            return
        }

        let cacheKey = ComposeSlashAiEngine.cacheKey(
            source: source, targetLanguage: target, tone: tone,
            glossaryFingerprint: glossaryFp, uiLocale: localeCode
        )

        if !forceRefresh, !isDemoActive,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           let cached = ComposeSlashAiEngine.decodeCacheEnvelope(from: cachedJson) {
            guard !Task.isCancelled else { return }
            applyResult(cached)
            return
        }

        do {
            let expandedText: String
            if sourceMode == .freeform, let replyMessageId = store.selectedDetail?.summary.id, glossaryParams.isEmpty {
                let instruction = ComposeSlashAiEngine.buildExpansionPrompt(
                    sourceText: source, isFreeformCommand: true,
                    targetLanguage: target, tone: tone, replyContext: nil
                )
                let replyRes = try await store.client.aiDraftReply(
                    messageId: replyMessageId, instruction: instruction, outputLanguage: target.aiLanguageCode
                )
                expandedText = ComposeSlashAiEngine.cleanAiOutput(replyRes.body)
            } else {
                let prompt = ComposeSlashAiEngine.buildExpansionPrompt(
                    sourceText: source, isFreeformCommand: sourceMode == .freeform,
                    targetLanguage: target, tone: tone, replyContext: store.selectedDetail?.textBody
                )
                let trRes = try await store.client.aiCompleteText(
                    system: "Compose Slash Snippet Expander", prompt: prompt, scenario: "compose",
                    outputLanguage: target.aiLanguageCode, responseFormat: nil,
                    glossary: glossaryParams.isEmpty ? nil : glossaryParams
                )
                expandedText = ComposeSlashAiEngine.cleanAiOutput(trRes.text)
            }
            guard !Task.isCancelled else { return }

            let uiLang = TranslationTargetLanguage.from(code: localeCode)
            let backText: String
            if target != uiLang, !expandedText.isEmpty {
                let backRes = try? await store.client.aiTranslateText(
                    subject: "", body: expandedText, targetLanguage: uiLang.aiLanguageCode,
                    tone: "literal", glossary: glossaryParams.isEmpty ? nil : glossaryParams
                )
                backText = ComposeSlashAiEngine.cleanAiOutput(backRes?.translatedBody ?? "")
            } else {
                backText = expandedText
            }
            guard !Task.isCancelled else { return }

            let factGuard = ComposeSlashAiEngine.verifyFacts(sourceTexts: [source], generatedText: expandedText)
            let liveResult = ComposeSlashAiExpansionResult(
                sourceInput: source, targetLanguage: target, tone: tone,
                expandedTargetText: expandedText, backTranslationText: backText,
                variableSuggestions: Array(variableSuggestions.values),
                glossaryAppliedCount: glossaryParams.count, factGuard: factGuard,
                usedLiveAi: true, fromCache: false, isDemo: false
            )
            applyResult(liveResult)

            if !isDemoActive, let encoded = ComposeSlashAiEngine.encodeCacheEnvelope(liveResult) {
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
        } catch {
            guard !Task.isCancelled else { return }
            if isDemoActive && AiBriefingHelper.isNotConfiguredError(error.localizedDescription) {
                applyDemoExpansion(source: source, target: target, tone: tone, glossaryCount: glossaryParams.count)
            } else {
                errorMessage = lf("compose.slash.ai.error_fmt", error.localizedDescription)
            }
        }
    }

    private func applyDemoExpansion(
        source: String,
        target: TranslationTargetLanguage,
        tone: ComposeSlashAiTone,
        glossaryCount: Int
    ) {
        applyResult(ComposeSlashAiEngine.demoExpansionResult(
            sourceInput: source, targetLanguage: target, tone: tone,
            variableSuggestions: Array(variableSuggestions.values),
            glossaryAppliedCount: glossaryCount, uiLocale: localeCode
        ))
    }

    @MainActor
    private func refreshBackTranslation() async {
        let targetBody = editedTargetText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !targetBody.isEmpty, !isBackTranslating else { return }
        let uiLang = TranslationTargetLanguage.from(code: localeCode)
        if resolvedTarget == uiLang { backTranslationText = targetBody; return }

        isBackTranslating = true
        defer { isBackTranslating = false }

        guard let store, isAiEnabled, !isCloudBlockedByPrivacy else {
            backTranslationText = ComposeSlashAiEngine.demoExpansionResult(
                sourceInput: effectiveSourceText, targetLanguage: resolvedTarget, tone: selectedTone,
                variableSuggestions: [], glossaryAppliedCount: TranslationGlossaryStore.shared.enabledCount,
                uiLocale: localeCode
            ).backTranslationText
            return
        }

        if let res = try? await store.client.aiTranslateText(
            subject: "", body: targetBody, targetLanguage: uiLang.aiLanguageCode,
            tone: "literal", glossary: TranslationGlossaryStore.shared.rpcGlossaryParams
        ) {
            let cleaned = ComposeSlashAiEngine.cleanAiOutput(res.translatedBody)
            if !cleaned.isEmpty { backTranslationText = cleaned }
        }
    }

    private func applyResult(_ expansion: ComposeSlashAiExpansionResult) {
        result = expansion
        editedTargetText = expansion.expandedTargetText
        backTranslationText = expansion.backTranslationText
    }

    private func insertWithMode(_ mode: ComposeSlashAiInsertMode) {
        let formatted = ComposeSlashAiEngine.formatForInsertion(
            mode: mode, targetText: editedTargetText, backTranslationText: backTranslationText, localeCode: localeCode
        )
        guard !formatted.isEmpty else { return }
        onInsertText(formatted)
        dismiss()
    }

    private func copyFormattedToPasteboard() {
        let formatted = ComposeSlashAiEngine.formatForInsertion(
            mode: .targetOnly, targetText: editedTargetText, backTranslationText: backTranslationText, localeCode: localeCode
        )
        guard !formatted.isEmpty else { return }
        let pb = NSPasteboard.general; pb.clearContents(); pb.setString(formatted, forType: .string)
        copiedFeedback = true; copyTask?.cancel()
        copyTask = Task {
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { copiedFeedback = false }
        }
    }

    private func pillBadge(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(fg)
            .padding(.horizontal, 7.5).padding(.vertical, 2.5).background(Capsule(style: .continuous).fill(bg)).lineLimit(1)
    }
}
