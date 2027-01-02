import PlumeAppCore
import PlumeComposeKit
import PlumeModels
import SwiftUI

/// 780×560 Atelier AI Lab sheet for generating `/slash` reply templates from briefs,
/// cloning localized multilingual variants with `{{variable}}` preservation guard,
/// and rewriting template tone/brevity.
struct ReplyTemplateAiLabSheetView: View {
    @Bindable var store: AppStore
    let initialMode: ReplyTemplateAiMode
    let sourceTitle: String
    let sourceShortcut: String
    let sourceBody: String
    let existingTemplates: [ReplyTemplate]
    let onApplyGenerated: (ReplyTemplateAiGeneratedResult, Bool) async -> Void
    let onApplyVariant: (ReplyTemplateAiVariantResult, Bool) async -> Void
    let onApplyRewrite: (ReplyTemplateAiRewriteResult) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var selectedMode: ReplyTemplateAiMode
    @State private var promptText: String = ""
    @State private var generateLanguage: ReplyTemplateAiLanguage
    @State private var generateTone: ReplyTemplateAiTone = .diplomatic
    @State private var includeVariables: Bool = true
    @State private var generatedResult: ReplyTemplateAiGeneratedResult? = nil

    @State private var targetLanguage: ReplyTemplateAiLanguage
    @State private var variantResult: ReplyTemplateAiVariantResult? = nil
    @State private var variantFromCache: Bool = false

    @State private var rewriteTone: ReplyTemplateAiTone = .concise
    @State private var rewriteResult: ReplyTemplateAiRewriteResult? = nil

    @State private var isRunning: Bool = false
    @State private var errorMessage: String? = nil

    init(
        store: AppStore,
        initialMode: ReplyTemplateAiMode,
        sourceTitle: String,
        sourceShortcut: String,
        sourceBody: String,
        existingTemplates: [ReplyTemplate],
        onApplyGenerated: @escaping (ReplyTemplateAiGeneratedResult, Bool) async -> Void,
        onApplyVariant: @escaping (ReplyTemplateAiVariantResult, Bool) async -> Void,
        onApplyRewrite: @escaping (ReplyTemplateAiRewriteResult) -> Void
    ) {
        self.store = store
        self.initialMode = initialMode
        self.sourceTitle = sourceTitle
        self.sourceShortcut = sourceShortcut
        self.sourceBody = sourceBody
        self.existingTemplates = existingTemplates
        self.onApplyGenerated = onApplyGenerated
        self.onApplyVariant = onApplyVariant
        self.onApplyRewrite = onApplyRewrite

        let locale = store.effectiveLocaleCode
        _selectedMode = State(initialValue: initialMode)
        _generateLanguage = State(initialValue: ReplyTemplateAiLanguage.defaultGenerateLanguage(localeCode: locale))
        _targetLanguage = State(
            initialValue: ReplyTemplateAiLanguage.defaultTarget(for: "\(sourceTitle)\n\(sourceBody)", localeCode: locale)
        )
    }

    private var locale: String { store.effectiveLocaleCode }
    private var resolvedLocale: String { ReplyTemplateAiL10n.resolvedLocaleCode(from: locale) }
    private var isAiLive: Bool { store.settings.ai.enabled }
    private var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode }
    private var canRunAiOrDemo: Bool { isAiLive || isDemoActive }
    private var hasSourceBody: Bool { !sourceBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    private var resolvedSourceTitle: String {
        let trimmed = sourceTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Reply Template" : trimmed
    }

    private var sourceVariables: [String] {
        ReplyTemplateAiEngine.extractVariables(from: "\(sourceTitle)\n\(sourceBody)")
    }

    private func l(_ key: String) -> String { ReplyTemplateAiL10n.string(key, localeCode: locale) }
    private func lf(_ key: String, _ args: CVarArg...) -> String {
        String(format: l(key), locale: Locale(identifier: resolvedLocale), arguments: args)
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)
            modeSegmentBar
            Divider().overlay(palette.borderSubtle)

            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    if !canRunAiOrDemo { aiDisabledCard }
                    if let errorMessage, !errorMessage.isEmpty { errorBanner(errorMessage) }

                    switch selectedMode {
                    case .generate: generateModeView
                    case .translateVariant: variantModeView
                    case .rewriteTone: rewriteModeView
                    }
                }
                .padding(PlumeMetrics.space4)
            }
            .background(palette.canvasDetail)

            SettingsFooterBar { footerBarContent }
        }
        .frame(width: 780, height: 560)
        .background(palette.canvasDetail)
    }

    // MARK: - Header & Mode Switcher

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "sparkles")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(l("ai_lab.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                Text(l("ai_lab.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            statusBadge(
                isAiLive ? l("ai_lab.live_badge") : l("ai_lab.demo_badge"),
                fg: isAiLive ? palette.accentSuccess : palette.accentAi,
                bg: isAiLive ? palette.accentSuccessSoft : palette.accentAiSoft
            )

            Button(l("ai_lab.done")) { dismiss() }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .focusEffectDisabled()
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasList)
    }

    private var modeSegmentBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            ForEach(ReplyTemplateAiMode.allCases) { mode in
                let isSelected = selectedMode == mode
                let pillShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                Button {
                    errorMessage = nil
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { selectedMode = mode }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: mode.systemImage).font(.system(size: 11, weight: .semibold))
                        Text(mode.localizedTitle(localeCode: locale))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(isSelected ? .semibold : .medium)
                    }
                    .foregroundStyle(isSelected ? palette.accentAi : palette.inkSecondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 7)
                    .background(pillShape.fill(isSelected ? palette.accentAiSoft : palette.surfaceSubtle))
                    .overlay(pillShape.strokeBorder(isSelected ? palette.accentAi.opacity(0.42) : palette.borderSubtle, lineWidth: 1))
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.98))
                .focusEffectDisabled()
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.canvasList.opacity(0.55))
    }

    // MARK: - Mode 1: Generate from Brief

    private var generateModeView: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            VStack(alignment: .leading, spacing: 6) {
                Text(l("ai_lab.generate.brief_label"))
                    .plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkSecondary)
                TextField(l("ai_lab.generate.brief_placeholder"), text: $promptText, axis: .vertical)
                    .textFieldStyle(.plain).lineLimit(2...4).plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkPrimary).padding(10)
                    .background(shape.fill(palette.surfaceCard))
                    .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(l("ai_lab.generate.presets_label")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                    ForEach(ReplyTemplateAiEngine.scenarioPresets) { preset in
                        Button {
                            promptText = l(preset.promptKey)
                            generateTone = preset.defaultTone
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "sparkles").font(.system(size: 9.5, weight: .semibold)).foregroundStyle(palette.accentAi)
                                Text(l(preset.titleKey)).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkPrimary)
                            }
                            .padding(.horizontal, 9).padding(.vertical, 4.5)
                            .background(Capsule(style: .continuous).fill(palette.surfaceSubtle))
                            .overlay(Capsule(style: .continuous).strokeBorder(palette.borderSubtle, lineWidth: 1))
                        }
                        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                        .focusEffectDisabled()
                    }
                }
            }

            HStack(spacing: PlumeMetrics.space3) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(l("ai_lab.generate.language_label")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                    Picker("", selection: $generateLanguage) {
                        ForEach(ReplyTemplateAiLanguage.allCases) { lang in
                            Text("\(lang.flagBadge) · \(lang.nativeName)").tag(lang)
                        }
                    }
                    .labelsHidden().frame(width: 170)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(l("ai_lab.generate.tone_label")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                    Picker("", selection: $generateTone) {
                        ForEach(ReplyTemplateAiTone.allCases) { tone in
                            Text(tone.localizedTitle(localeCode: locale)).tag(tone)
                        }
                    }
                    .labelsHidden().frame(width: 150)
                }

                Toggle(isOn: $includeVariables) {
                    Text(l("ai_lab.generate.include_vars")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary)
                }
                .toggleStyle(.switch).controlSize(.small).padding(.top, 16)

                Spacer()

                runActionButton(
                    icon: "wand.and.stars",
                    runningTitle: l("ai_lab.generate.running"),
                    idleTitle: l("ai_lab.generate.run"),
                    disabled: !canRunAiOrDemo || isRunning || promptText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ) { Task { await executeGenerate() } }
                .padding(.top, 14)
            }

            if let generatedResult { generatedResultCard(generatedResult) }
        }
    }

    private func generatedResultCard(_ result: ReplyTemplateAiGeneratedResult) -> some View {
        let cardShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
            HStack(spacing: 8) {
                Text(l("ai_lab.generate.result_title")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.accentAi)
                Spacer()
                Text("/\(result.shortcut)")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(palette.accentPrimary)
                    .padding(.horizontal, 7).padding(.vertical, 2.5)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.accentPrimarySoft))
                statusBadge(result.category.localizedTitle(localeCode: locale), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
            }

            Text(result.title).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
            Text(result.body)
                .plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkPrimary)
                .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(10)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))

            if !result.variables.isEmpty {
                HStack(spacing: 6) {
                    Text(l("ai_lab.generate.variables_label")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                    ForEach(result.variables, id: \.self) { tokenPill($0, ok: true) }
                }
            }

            HStack(spacing: PlumeMetrics.space2) {
                Spacer()
                Button(l("ai_lab.generate.load_editor")) {
                    Task { await onApplyGenerated(result, true); dismiss() }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))

                Button(l("ai_lab.generate.save_new")) {
                    Task { await onApplyGenerated(result, false); dismiss() }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            }
        }
        .padding(PlumeMetrics.space3)
        .background(cardShape.fill(palette.surfaceCard))
        .overlay(cardShape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Mode 2: Multilingual Variant Cloner

    private var variantModeView: some View {
        let cardShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text(l("ai_lab.variant.source_label")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkSecondary)
                    if !sourceShortcut.isEmpty {
                        Text("/\(ReplyTemplatesStudioEngine.sanitizeShortcut(sourceShortcut))")
                            .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(palette.accentPrimary)
                    }
                    Spacer()
                    ForEach(sourceVariables, id: \.self) { tokenPill($0, ok: true) }
                }

                if !hasSourceBody {
                    warningCallout(l("ai_lab.variant.empty_source"))
                } else {
                    Text("\(resolvedSourceTitle)\n\(sourceBody)")
                        .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(3)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(9)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(l("ai_lab.variant.target_label")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                    ForEach(ReplyTemplateAiLanguage.allCases) { lang in
                        let isSelected = targetLanguage == lang
                        Button {
                            targetLanguage = lang; variantResult = nil; variantFromCache = false
                        } label: {
                            HStack(spacing: 4) {
                                Text(lang.flagBadge).font(.system(size: 10, weight: .bold, design: .monospaced))
                                Text(lang.nativeName).plumeFont(PlumeTypography.timestamp)
                            }
                            .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkSecondary)
                            .padding(.horizontal, 9).padding(.vertical, 5)
                            .background(Capsule(style: .continuous).fill(isSelected ? palette.accentPrimarySoft : palette.surfaceSubtle))
                            .overlay(Capsule(style: .continuous).strokeBorder(isSelected ? palette.accentPrimary.opacity(0.42) : palette.borderSubtle, lineWidth: 1))
                        }
                        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                        .focusEffectDisabled()
                    }
                }
            }

            HStack(spacing: PlumeMetrics.space3) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(l("ai_lab.variant.culture_label")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                    Text(targetLanguage.culturalRegisterNote(localeCode: locale)).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                }
                Spacer()
                runActionButton(
                    icon: "globe",
                    runningTitle: l("ai_lab.variant.running"),
                    idleTitle: l("ai_lab.variant.run"),
                    disabled: !canRunAiOrDemo || isRunning || !hasSourceBody
                ) { Task { await executeTranslateVariant() } }
            }

            if let variantResult {
                VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                    HStack(spacing: 8) {
                        variableAuditBadge(variantResult.variableAudit)
                        Spacer()
                        if variantFromCache {
                            statusBadge(l("ai_lab.cached_badge"), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                        }
                        Text("/\(variantResult.suggestedShortcut)")
                            .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(palette.accentPrimary)
                            .padding(.horizontal, 7).padding(.vertical, 2.5)
                            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.accentPrimarySoft))
                        statusBadge(variantResult.languageTag, fg: palette.inkSecondary, bg: palette.surfaceSubtle)
                    }

                    HStack(alignment: .top, spacing: PlumeMetrics.space2 + 2) {
                        comparisonBox(header: l("ai_lab.variant.original_col"), title: variantResult.sourceTitle, bodyText: variantResult.sourceBody)
                        comparisonBox(header: "\(l("ai_lab.variant.localized_col")) · \(variantResult.targetLanguage.nativeName)", title: variantResult.translatedTitle, bodyText: variantResult.translatedBody)
                    }

                    HStack(spacing: PlumeMetrics.space2) {
                        Spacer()
                        Button(l("ai_lab.variant.replace_draft")) {
                            Task { await onApplyVariant(variantResult, false); dismiss() }
                        }
                        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))

                        Button(l("ai_lab.variant.save_new")) {
                            Task { await onApplyVariant(variantResult, true); dismiss() }
                        }
                        .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                    }
                }
                .padding(PlumeMetrics.space3)
                .background(cardShape.fill(palette.surfaceCard))
                .overlay(cardShape.strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
        }
    }

    // MARK: - Mode 3: Tone & Brevity Rewriter

    private var rewriteModeView: some View {
        let cardShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            if !hasSourceBody { warningCallout(l("ai_lab.rewrite.empty_source")) }

            HStack(spacing: PlumeMetrics.space2) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(l("ai_lab.rewrite.tone_label")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                    HStack(spacing: 6) {
                        ForEach(ReplyTemplateAiTone.rewriteCases) { tone in
                            let isSelected = rewriteTone == tone
                            Button { rewriteTone = tone } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: tone.systemImage).font(.system(size: 10, weight: .semibold))
                                    Text(tone.localizedTitle(localeCode: locale))
                                        .plumeFont(PlumeTypography.caption).fontWeight(isSelected ? .semibold : .medium)
                                }
                                .foregroundStyle(isSelected ? palette.accentAi : palette.inkSecondary)
                                .padding(.horizontal, 10).padding(.vertical, 5)
                                .background(Capsule(style: .continuous).fill(isSelected ? palette.accentAiSoft : palette.surfaceSubtle))
                                .overlay(Capsule(style: .continuous).strokeBorder(isSelected ? palette.accentAi.opacity(0.42) : palette.borderSubtle, lineWidth: 1))
                            }
                            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                            .focusEffectDisabled()
                        }
                    }
                }
                Spacer()
                runActionButton(
                    icon: "slider.horizontal.3",
                    runningTitle: l("ai_lab.rewrite.running"),
                    idleTitle: l("ai_lab.rewrite.run"),
                    disabled: !canRunAiOrDemo || isRunning || !hasSourceBody
                ) { Task { await executeRewriteTone() } }
                .padding(.top, 14)
            }

            if let rewriteResult {
                VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                    HStack(spacing: 8) {
                        variableAuditBadge(rewriteResult.variableAudit)
                        Spacer()
                        statusBadge(lf("ai_lab.rewrite.delta_chars", Int64(rewriteResult.deltaCharacters)), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                    }

                    HStack(alignment: .top, spacing: PlumeMetrics.space2 + 2) {
                        comparisonBox(header: l("ai_lab.rewrite.before_col"), title: nil, bodyText: rewriteResult.originalBody)
                        comparisonBox(header: lf("ai_lab.rewrite.after_col", rewriteResult.tone.localizedTitle(localeCode: locale)), title: nil, bodyText: rewriteResult.rewrittenBody)
                    }

                    HStack {
                        Spacer()
                        Button(l("ai_lab.rewrite.apply")) { onApplyRewrite(rewriteResult); dismiss() }
                            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                    }
                }
                .padding(PlumeMetrics.space3)
                .background(cardShape.fill(palette.surfaceCard))
                .overlay(cardShape.strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
        }
    }

    // MARK: - Reusable Components

    private func runActionButton(
        icon: String,
        runningTitle: String,
        idleTitle: String,
        disabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if isRunning { ProgressView().controlSize(.small) }
                else { Image(systemName: icon).font(.system(size: 11, weight: .semibold)) }
                Text(isRunning ? runningTitle : idleTitle)
            }
        }
        .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: false))
        .disabled(disabled)
    }

    private func warningCallout(_ text: String) -> some View {
        Text(text)
            .plumeFont(PlumeTypography.caption).foregroundStyle(palette.accentWarning)
            .padding(10).frame(maxWidth: .infinity, alignment: .leading)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentWarningSoft))
    }

    private func comparisonBox(header: String, title: String?, bodyText: String) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return VStack(alignment: .leading, spacing: 5) {
            Text(header).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkSecondary)
            if let title, !title.isEmpty {
                Text(title).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
            }
            Text(bodyText)
                .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary)
                .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(10).frame(maxWidth: .infinity, alignment: .topLeading)
        .background(shape.fill(palette.surfaceSubtle))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func variableAuditBadge(_ audit: ReplyTemplateVariableAudit) -> some View {
        if audit.expectedVariables.isEmpty {
            return statusBadge(l("ai_lab.audit.no_vars"), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
        }
        if audit.isFullyPreserved {
            return statusBadge(
                lf("ai_lab.audit.preserved_all", Int64(audit.preservedVariables.count), Int64(audit.expectedVariables.count)),
                fg: palette.accentSuccess, bg: palette.accentSuccessSoft
            )
        }
        return statusBadge(
            lf("ai_lab.audit.missing", Int64(audit.missingVariables.count), audit.missingVariables.joined(separator: ", ")),
            fg: palette.accentWarning, bg: palette.accentWarningSoft
        )
    }

    private func tokenPill(_ token: String, ok: Bool) -> some View {
        Text(token)
            .font(.system(size: 10, weight: .semibold, design: .monospaced))
            .foregroundStyle(ok ? palette.accentPrimary : palette.accentWarning)
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(ok ? palette.accentPrimarySoft : palette.accentWarningSoft))
    }

    private func statusBadge(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(fg)
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(Capsule(style: .continuous).fill(bg)).lineLimit(1)
    }

    private var aiDisabledCard: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return HStack(spacing: PlumeMetrics.space3) {
            Image(systemName: "sparkles.rectangle.stack").font(.system(size: 18, weight: .semibold)).foregroundStyle(palette.accentWarning)
            VStack(alignment: .leading, spacing: 2) {
                Text(l("ai_lab.disabled.title")).plumeFont(PlumeTypography.callout).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                Text(l("ai_lab.disabled.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: PlumeMetrics.space2)
            Button(l("ai_lab.disabled.open_settings")) {
                store.selectedSettingsTab = .ai; dismiss(); openSettings()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
        }
        .padding(PlumeMetrics.space3)
        .background(shape.fill(palette.accentWarningSoft.opacity(0.65)))
        .overlay(shape.strokeBorder(palette.accentWarning.opacity(0.32), lineWidth: 1))
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 11.5)).foregroundStyle(palette.accentDanger)
            Text(message).plumeFont(PlumeTypography.caption).foregroundStyle(palette.accentDanger).lineLimit(2)
            Spacer()
        }
        .padding(.horizontal, 10).padding(.vertical, 7)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentDangerSoft))
    }

    private var footerBarContent: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "shield.checkmark").font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.accentAi)
            Text(sourceVariables.isEmpty ? l("ai_lab.audit.no_vars") : "\(sourceVariables.count) {{var}}: \(sourceVariables.joined(separator: " · "))")
                .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkTertiary).lineLimit(1)
            Spacer()
        }
    }

    // MARK: - Actions

    private func executeGenerate() async {
        let prompt = promptText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !prompt.isEmpty else { return }
        errorMessage = nil; isRunning = true; defer { isRunning = false }
        do {
            generatedResult = try await ReplyTemplateAiLabService.generate(
                store: store, prompt: prompt, language: generateLanguage,
                tone: generateTone, includeVariables: includeVariables, existingTemplates: existingTemplates
            )
        } catch {
            errorMessage = lf("ai_lab.error.prefix", error.localizedDescription)
        }
    }

    private func executeTranslateVariant() async {
        guard hasSourceBody else { return }
        errorMessage = nil; variantFromCache = false; isRunning = true; defer { isRunning = false }
        do {
            let outcome = try await ReplyTemplateAiLabService.translateVariant(
                store: store, title: resolvedSourceTitle, shortcut: sourceShortcut,
                body: sourceBody.trimmingCharacters(in: .whitespacesAndNewlines),
                targetLanguage: targetLanguage, existingTemplates: existingTemplates, localeCode: locale
            )
            variantResult = outcome.result
            variantFromCache = outcome.fromCache
        } catch {
            errorMessage = lf("ai_lab.error.prefix", error.localizedDescription)
        }
    }

    private func executeRewriteTone() async {
        guard hasSourceBody else { return }
        errorMessage = nil; isRunning = true; defer { isRunning = false }
        do {
            rewriteResult = try await ReplyTemplateAiLabService.rewriteTone(
                store: store, sourceTitle: resolvedSourceTitle,
                body: sourceBody.trimmingCharacters(in: .whitespacesAndNewlines), tone: rewriteTone
            )
        } catch {
            errorMessage = lf("ai_lab.error.prefix", error.localizedDescription)
        }
    }
}
