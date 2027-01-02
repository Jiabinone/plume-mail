#if canImport(AppKit)
import AppKit
#endif
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumePrivacyKit
import SwiftUI

/// 760×600 centered Atelier studio combining a full Bilingual Clause & Risk Matrix
/// with a 7-language Cross-Language Concierge & Handover Draft Generator.
package struct StructuredEntityAiStudioSheetView: View {
    @Bindable package var store: AppStore
    package let entity: StructuredEntity
    package let emailContext: StructuredEntityEmailContext
    package let initialDecode: StructuredEntityAiDecodeResult?
    package let onDecodeUpdated: ((StructuredEntityAiDecodeResult) -> Void)?
    package let onOpenInCompose: ((_ recipient: String, _ subject: String, _ body: String, _ language: StructuredEntityAiLanguage) -> Void)?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openWindow) private var openWindow
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var decodeResult: StructuredEntityAiDecodeResult
    @State private var decodeTargetLanguage: StructuredEntityAiLanguage
    @State private var selectedIntent: StructuredEntityActionIntent
    @State private var draftTargetLanguage: StructuredEntityAiLanguage
    @State private var userNote: String = ""
    @State private var draftRecipient: String = ""
    @State private var draftSubject: String = ""
    @State private var draftBody: String = ""
    @State private var backTranslatedSubject: String = ""
    @State private var backTranslatedBody: String = ""
    @State private var isGeneratingDraft: Bool = false
    @State private var isBackTranslating: Bool = false
    @State private var draftError: String? = nil
    @State private var copiedTag: String? = nil
    @State private var draftTask: Task<Void, Never>? = nil
    @State private var copyResetTask: Task<Void, Never>? = nil

    private var localeCode: String { store.effectiveLocaleCode }
    private var motherTongue: StructuredEntityAiLanguage { StructuredEntityAiLanguage.default(forLocale: localeCode) }
    private var isAiLive: Bool { store.settings.ai.enabled }
    private var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo") }

    private var liveFactGuard: StructuredEntityFactGuardReport {
        StructuredEntityAiEngine.evaluateFactGuard(
            lockedFacts: StructuredEntityAiEngine.extractLockedFacts(from: entity),
            against: [draftSubject, draftBody]
        )
    }

    package init(
        store: AppStore,
        entity: StructuredEntity,
        emailContext: StructuredEntityEmailContext,
        initialDecode: StructuredEntityAiDecodeResult?,
        initialTargetLanguage: StructuredEntityAiLanguage,
        onDecodeUpdated: ((StructuredEntityAiDecodeResult) -> Void)? = nil,
        onOpenInCompose: ((_ recipient: String, _ subject: String, _ body: String, _ language: StructuredEntityAiLanguage) -> Void)? = nil
    ) {
        self.store = store
        self.entity = entity
        self.emailContext = emailContext
        self.initialDecode = initialDecode
        self.onDecodeUpdated = onDecodeUpdated
        self.onOpenInCompose = onOpenInCompose

        let locale = store.effectiveLocaleCode
        let demo = store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
        let resolvedDecode = initialDecode ?? StructuredEntityAiEngine.buildHeuristicDecode(
            entity: entity,
            subject: emailContext.subject,
            bodySnippet: emailContext.bodySnippet,
            targetLanguage: initialTargetLanguage,
            userLocaleCode: locale,
            isDemo: demo,
            sourceKind: demo ? .demoFixture : .heuristic
        )
        let defaultIntent = StructuredEntityActionIntent.defaultIntent(for: entity)
        let recommendedDraftLang = StructuredEntityAiEngine.recommendedConciergeLanguage(
            for: entity,
            sourceLanguage: resolvedDecode.sourceLanguage,
            intent: defaultIntent,
            uiLocaleCode: locale
        )

        self._decodeResult = State(initialValue: resolvedDecode)
        self._decodeTargetLanguage = State(initialValue: initialTargetLanguage)
        self._selectedIntent = State(initialValue: defaultIntent)
        self._draftTargetLanguage = State(initialValue: recommendedDraftLang)
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            hairlineDivider
            HStack(spacing: 0) {
                leftMatrixPane.frame(width: 310)
                Rectangle().fill(palette.borderSubtle).frame(width: 1)
                rightConciergePane.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            hairlineDivider
            footerBar
        }
        .frame(width: 760, height: 600)
        .background(palette.canvasDetail)
        .onExitCommand { dismiss() }
        .task(id: entity.id) {
            onDecodeUpdated?(decodeResult)
            triggerGenerateDraft(useLiveAi: isAiLive)
        }
        .onDisappear {
            draftTask?.cancel(); draftTask = nil
            copyResetTask?.cancel(); copyResetTask = nil
        }
    }

    // MARK: - Header Bar

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).strokeBorder(palette.accentAi.opacity(0.26), lineWidth: 1)
                Image(systemName: entityIconName)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(entityTitle).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary).lineLimit(1)
                    languagePairPill
                    factGuardHeaderBadge
                }
                Text(l("entity_ai.studio.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            Button { dismiss() } label: {
                Text(l("entity_ai.studio.close")).plumeFont(PlumeTypography.caption).fontWeight(.medium)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
    }

    private var languagePairPill: some View {
        Menu {
            ForEach(StructuredEntityAiLanguage.allCases) { lang in
                Button {
                    decodeTargetLanguage = lang
                    rebuildDecode(for: lang)
                } label: {
                    if decodeTargetLanguage == lang { Label("\(lang.flagBadge) · \(lang.nativeName)", systemImage: "checkmark") }
                    else { Text("\(lang.flagBadge) · \(lang.nativeName)") }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Text("\(decodeResult.sourceLanguage.flagBadge) → \(decodeTargetLanguage.nativeName)")
                    .font(.system(size: 10, weight: .semibold))
                    .lineLimit(1)
                Image(systemName: "chevron.down").font(.system(size: 8.5, weight: .semibold))
            }
            .foregroundStyle(palette.accentAi)
            .padding(.horizontal, 7).padding(.vertical, 3)
            .background(Capsule().fill(palette.accentAiSoft))
        }
        .menuStyle(.borderlessButton)
        .fixedSize(horizontal: true, vertical: false)
    }

    private var factGuardHeaderBadge: some View {
        let fg = liveFactGuard.isAllPreserved ? palette.accentSuccess : palette.accentWarning
        let bg = liveFactGuard.isAllPreserved ? palette.accentSuccessSoft : palette.accentWarningSoft
        return HStack(spacing: 4) {
            Image(systemName: liveFactGuard.isAllPreserved ? "lock.shield.fill" : "exclamationmark.triangle.fill")
                .font(.system(size: 9.5, weight: .semibold))
            Text("\(liveFactGuard.matchedCount)/\(liveFactGuard.totalCount)")
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
        }
        .foregroundStyle(fg)
        .padding(.horizontal, 7).padding(.vertical, 3)
        .background(Capsule().fill(bg))
        .fixedSize(horizontal: true, vertical: false)
    }

    // MARK: - Left Pane

    private var leftMatrixPane: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                Text(l("entity_ai.studio.left_title")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkTertiary)

                VStack(alignment: .leading, spacing: 4) {
                    Text(decodeResult.summaryPrimary).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                    if !decodeResult.summarySecondary.isEmpty && decodeResult.summarySecondary != decodeResult.summaryPrimary {
                        Text(decodeResult.summarySecondary).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(10).frame(maxWidth: .infinity, alignment: .leading).cardBox(palette: palette)

                VStack(alignment: .leading, spacing: 6) {
                    Text(l("entity_ai.drawer.fields_heading")).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(palette.inkTertiary)
                    ForEach(decodeResult.fields) { field in
                        HStack(alignment: .top, spacing: 8) {
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 4) {
                                    Text(field.translatedLabel).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(palette.inkSecondary)
                                    if field.isLockedFact {
                                        Image(systemName: "lock.fill").font(.system(size: 8.5, weight: .semibold)).foregroundStyle(palette.accentSuccess)
                                    }
                                }
                                Text(field.translatedValue)
                                    .font(field.isMonospaced ? .system(size: 11.5, weight: .semibold, design: .monospaced) : .system(size: 11.5, weight: .semibold))
                                    .foregroundStyle(palette.inkPrimary).textSelection(.enabled)
                                if field.secondaryValue != field.translatedValue {
                                    Text("\(field.originalLabel): \(field.secondaryValue)").font(.system(size: 10)).foregroundStyle(palette.inkTertiary)
                                }
                            }
                            Spacer(minLength: 4)
                            Button {
                                copySnippet(field.translatedValue, toast: lf("entity_ai.drawer.toast_copied_val", field.translatedValue))
                            } label: {
                                Image(systemName: "doc.on.doc").font(.system(size: 10.5, weight: .medium)).foregroundStyle(palette.inkTertiary)
                            }.buttonStyle(.plain)
                        }
                        .padding(8).cardBox(palette: palette)
                    }
                }

                if !decodeResult.catches.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(l("entity_ai.drawer.catches_heading")).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(palette.inkTertiary)
                        ForEach(decodeResult.catches) { item in
                            let c = riskColors(item.severity)
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 5) {
                                    Image(systemName: item.severity.systemImage).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(c.fg)
                                    Text(item.titlePrimary).font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.inkPrimary)
                                }
                                Text(item.detailPrimary).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                                Text(item.actionHintPrimary).font(.system(size: 10.5, weight: .medium)).foregroundStyle(c.fg)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .padding(8).frame(maxWidth: .infinity, alignment: .leading)
                            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(c.bg))
                            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(c.fg.opacity(0.24), lineWidth: 1))
                        }
                    }
                }

                if !decodeResult.nextStepsPrimary.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(l("entity_ai.drawer.next_steps_heading")).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(palette.inkTertiary)
                        ForEach(Array(decodeResult.nextStepsPrimary.enumerated()), id: \.offset) { idx, step in
                            HStack(alignment: .top, spacing: 6) {
                                Text("\(idx + 1).").font(.system(size: 11, weight: .semibold, design: .monospaced)).foregroundStyle(palette.accentAi)
                                Text(step).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
            }
            .padding(PlumeMetrics.space3)
        }
        .background(palette.canvasList.opacity(0.65))
    }

    // MARK: - Right Pane

    private var rightConciergePane: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                HStack {
                    Text(l("entity_ai.studio.right_title")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkTertiary)
                    Spacer()
                    if isGeneratingDraft {
                        HStack(spacing: 5) {
                            ProgressView().controlSize(.mini)
                            Text(l("entity_ai.studio.generating")).font(.system(size: 10.5)).foregroundStyle(palette.inkSecondary).lineLimit(1)
                        }
                    }
                }
                intentSelectorSection
                languageAndNoteSection
                draftEditorSection
                backTranslationSection
                factGuardDetailSection
            }
            .padding(PlumeMetrics.space3)
        }
    }

    private var intentSelectorSection: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(l("entity_ai.studio.intent_label")).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(palette.inkTertiary)
            PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                ForEach(StructuredEntityActionIntent.intents(for: entity.kind)) { intent in
                    let selected = selectedIntent == intent
                    Button {
                        guard selectedIntent != intent else { return }
                        selectedIntent = intent
                        draftTargetLanguage = StructuredEntityAiEngine.recommendedConciergeLanguage(
                            for: entity, sourceLanguage: decodeResult.sourceLanguage, intent: intent, uiLocaleCode: localeCode
                        )
                        triggerGenerateDraft(useLiveAi: isAiLive)
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: intent.systemImage).font(.system(size: 10.5, weight: .semibold))
                            Text(intent.localizedTitle(localeCode: localeCode)).font(.system(size: 11, weight: selected ? .semibold : .medium)).lineLimit(1)
                        }
                        .foregroundStyle(selected ? palette.accentAi : palette.inkPrimary)
                        .padding(.horizontal, 9).padding(.vertical, 5)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(selected ? palette.accentAiSoft : palette.surfaceCard))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(selected ? palette.accentAi.opacity(0.45) : palette.borderSubtle, lineWidth: 1))
                    }
                    .buttonStyle(PlumePressButtonStyle()).focusEffectDisabled().fixedSize(horizontal: true, vertical: false)
                }
            }
            Text(selectedIntent.localizedSubtitle(localeCode: localeCode)).font(.system(size: 10.5)).foregroundStyle(palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    private var languageAndNoteSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(l("entity_ai.studio.target_lang_label")).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(palette.inkTertiary)
                Menu {
                    ForEach(StructuredEntityAiLanguage.allCases) { lang in
                        Button {
                            draftTargetLanguage = lang
                            triggerGenerateDraft(useLiveAi: isAiLive)
                        } label: {
                            if draftTargetLanguage == lang { Label("\(lang.flagBadge) · \(lang.nativeName)", systemImage: "checkmark") }
                            else { Text("\(lang.flagBadge) · \(lang.nativeName)") }
                        }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "globe").font(.system(size: 10.5, weight: .semibold))
                        Text(draftTargetLanguage.nativeName).font(.system(size: 11, weight: .semibold))
                    }
                    .foregroundStyle(palette.inkPrimary).padding(.horizontal, 8).padding(.vertical, 4).cardBox(palette: palette)
                }
                .menuStyle(.borderlessButton).fixedSize(horizontal: true, vertical: false)

                if decodeResult.sourceLanguage != draftTargetLanguage && !selectedIntent.isInternalHandover {
                    Button {
                        draftTargetLanguage = decodeResult.sourceLanguage
                        triggerGenerateDraft(useLiveAi: isAiLive)
                    } label: {
                        Text(lf("entity_ai.studio.auto_vendor_lang", decodeResult.sourceLanguage.nativeName)).font(.system(size: 10.5, weight: .medium))
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true)).fixedSize(horizontal: true, vertical: false)
                }

                Spacer()
                PlumeSubtlePillButton(
                    title: l("entity_ai.studio.regenerate_ai"), systemImage: "sparkles", prominentTint: palette.accentAi,
                    horizontalPadding: 8, isLoading: isGeneratingDraft
                ) {
                    triggerGenerateDraft(useLiveAi: isAiLive)
                }.fixedSize(horizontal: true, vertical: false)
            }

            if let draftError, !draftError.isEmpty {
                Text(draftError).plumeFont(PlumeTypography.caption).foregroundStyle(palette.accentWarning).fixedSize(horizontal: false, vertical: true)
            }

            labeledFieldRow(label: l("entity_ai.studio.to_label"), placeholder: l("entity_ai.studio.to_placeholder"), text: $draftRecipient)
            labeledFieldRow(label: l("entity_ai.studio.note_label"), placeholder: l("entity_ai.studio.note_placeholder"), text: $userNote) {
                triggerGenerateDraft(useLiveAi: isAiLive)
            }
        }
    }

    private func labeledFieldRow(
        label: String,
        placeholder: String,
        text: Binding<String>,
        onSubmit: (() -> Void)? = nil
    ) -> some View {
        HStack(spacing: 8) {
            Text(label).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(palette.inkTertiary).frame(width: 52, alignment: .leading)
            TextField(placeholder, text: text)
                .textFieldStyle(.plain).font(.system(size: 11.5))
                .padding(.horizontal, 8).padding(.vertical, 5).cardBox(palette: palette)
                .onSubmit { onSubmit?() }
        }
    }

    private var draftEditorSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(l("entity_ai.studio.subject_label")).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(palette.inkTertiary)
            TextField("", text: $draftSubject)
                .textFieldStyle(.plain).font(.system(size: 12, weight: .semibold))
                .padding(.horizontal, 8).padding(.vertical, 6).cardBox(palette: palette)

            Text(l("entity_ai.studio.body_label")).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(palette.inkTertiary)
            TextEditor(text: $draftBody)
                .font(.system(size: 12)).scrollContentBackground(.hidden)
                .padding(6).frame(minHeight: 125, maxHeight: 160).cardBox(palette: palette)
        }
    }

    private var backTranslationSection: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(lf("entity_ai.studio.back_translation_title", motherTongue.nativeName))
                    .font(.system(size: 10.5, weight: .semibold)).foregroundStyle(palette.inkTertiary)
                Spacer()
                Button { Task { await refreshBackTranslation() } } label: {
                    HStack(spacing: 4) {
                        if isBackTranslating { ProgressView().controlSize(.mini) }
                        else { Image(systemName: "arrow.triangle.2.circlepath").font(.system(size: 9.5, weight: .semibold)) }
                        Text(l("entity_ai.studio.back_translation_verify")).font(.system(size: 10.5, weight: .medium))
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true)).disabled(isBackTranslating)
            }
            VStack(alignment: .leading, spacing: 4) {
                if isBackTranslating {
                    Text(l("entity_ai.studio.back_translation_loading")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                } else {
                    if !backTranslatedSubject.isEmpty {
                        Text(backTranslatedSubject).font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.inkPrimary).textSelection(.enabled)
                    }
                    Text(backTranslatedBody).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                }
            }
            .padding(8).frame(maxWidth: .infinity, alignment: .leading)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
    }

    private var factGuardDetailSection: some View {
        let fg = liveFactGuard
        let toneFg = fg.isAllPreserved ? palette.accentSuccess : palette.accentWarning
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: fg.isAllPreserved ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                    .font(.system(size: 11, weight: .semibold)).foregroundStyle(toneFg)
                Text(
                    fg.totalCount == 0 ? l("entity_ai.studio.fact_guard_empty") :
                        (fg.isAllPreserved ? lf("entity_ai.studio.fact_guard_all_ok", Int64(fg.matchedCount), Int64(fg.totalCount))
                                           : lf("entity_ai.studio.fact_guard_missing", Int64(fg.missingFacts.count)))
                )
                .font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.inkPrimary)
                Spacer()
                if !fg.missingFacts.isEmpty {
                    Button {
                        draftBody = StructuredEntityAiEngine.appendMissingFactsToDraft(
                            body: draftBody, missingFacts: fg.missingFacts, targetLanguage: draftTargetLanguage
                        )
                        store.showActionToast(l("entity_ai.studio.toast_inserted_missing"))
                    } label: {
                        Text(l("entity_ai.studio.insert_missing")).font(.system(size: 10.5, weight: .semibold))
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                }
            }
            if !fg.items.isEmpty {
                PlumeFlowLayout(horizontalSpacing: 5, verticalSpacing: 5) {
                    ForEach(fg.items) { item in
                        HStack(spacing: 4) {
                            Image(systemName: item.preserved ? "checkmark.circle.fill" : "xmark.circle.fill").font(.system(size: 9.5, weight: .semibold))
                            Text(item.fact).font(.system(size: 10.5, weight: .medium, design: .monospaced)).lineLimit(1)
                        }
                        .foregroundStyle(item.preserved ? palette.accentSuccess : palette.accentDanger)
                        .padding(.horizontal, 7).padding(.vertical, 3)
                        .background(Capsule().fill(item.preserved ? palette.accentSuccessSoft : palette.accentDangerSoft))
                        .fixedSize(horizontal: true, vertical: false)
                    }
                }
            }
        }
        .padding(8).frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(toneFg.opacity(0.28), lineWidth: 1))
    }

    // MARK: - Footer

    private var footerBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Button {
                let bilingual = "[\(draftTargetLanguage.nativeName)]\nSubject: \(draftSubject)\n\n\(draftBody)\n\n---\n[\(motherTongue.nativeName)]\n\(backTranslatedSubject)\n\n\(backTranslatedBody)"
                copySnippet(bilingual, tag: "bilingual", toast: l("entity_ai.studio.toast_copied_bilingual"))
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: copiedTag == "bilingual" ? "checkmark" : "doc.on.doc").font(.system(size: 11, weight: .semibold))
                    Text(copiedTag == "bilingual" ? l("entity_ai.studio.copied") : l("entity_ai.studio.copy_bilingual")).plumeFont(PlumeTypography.caption).fontWeight(.medium)
                }
            }.buttonStyle(SettingsActionButtonStyle(variant: .secondary))

            Button {
                copySnippet("Subject: \(draftSubject)\n\n\(draftBody)", tag: "target", toast: l("entity_ai.studio.toast_copied_target"))
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: copiedTag == "target" ? "checkmark" : "doc.on.doc.fill").font(.system(size: 11, weight: .semibold))
                    Text(copiedTag == "target" ? l("entity_ai.studio.copied") : l("entity_ai.studio.copy_target")).plumeFont(PlumeTypography.caption).fontWeight(.medium)
                }
            }.buttonStyle(SettingsActionButtonStyle(variant: .secondary))

            Spacer()

            Button { openDraftInCompose() } label: {
                HStack(spacing: 5) {
                    Image(systemName: "square.and.pencil").font(.system(size: 11, weight: .semibold))
                    Text(l("entity_ai.studio.open_compose")).plumeFont(PlumeTypography.caption).fontWeight(.semibold)
                }
            }.buttonStyle(SettingsActionButtonStyle(variant: .primary))
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space2 + 2)
    }

    // MARK: - Actions

    private func rebuildDecode(for lang: StructuredEntityAiLanguage) {
        let updated = StructuredEntityAiEngine.buildHeuristicDecode(
            entity: entity, subject: emailContext.subject, bodySnippet: emailContext.bodySnippet,
            targetLanguage: lang, userLocaleCode: localeCode, isDemo: isDemoActive,
            sourceKind: isDemoActive ? .demoFixture : .heuristic
        )
        decodeResult = updated
        onDecodeUpdated?(updated)
    }

    private func triggerGenerateDraft(useLiveAi: Bool) {
        draftTask?.cancel()
        draftTask = Task { await runGenerateDraft(useLiveAi: useLiveAi) }
    }

    private func runGenerateDraft(useLiveAi: Bool) async {
        draftError = nil
        let suggestedTo = selectedIntent.isInternalHandover ? "" : emailContext.senderAddress
        let accountName = store.accounts.first?.email.name ?? store.accounts.first?.displayName ?? ""
        let local = StructuredEntityAiEngine.buildHeuristicActionDraft(
            entity: entity, intent: selectedIntent, targetLanguage: draftTargetLanguage,
            userLocaleCode: localeCode, senderName: accountName, suggestedRecipient: suggestedTo,
            userNote: userNote, isDemo: isDemoActive
        )
        if draftRecipient.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !selectedIntent.isInternalHandover {
            draftRecipient = local.suggestedRecipient
        }
        if !useLiveAi {
            applyDraft(local); return
        }

        isGeneratingDraft = true
        defer { isGeneratingDraft = false }
        let glossary = StructuredEntityAiEngine.buildTranslationGlossary(for: entity)
        do {
            let translated = try await store.client.aiTranslateText(
                subject: local.subject, body: local.body, targetLanguage: draftTargetLanguage.aiLanguageCode,
                tone: selectedIntent.isInternalHandover ? "natural" : "formal", glossary: glossary.isEmpty ? nil : glossary
            )
            guard !Task.isCancelled else { return }
            var backSubj = local.backTranslatedSubject, backBody = local.backTranslatedBody
            if draftTargetLanguage != motherTongue {
                if let back = try? await store.client.aiTranslateText(
                    subject: translated.translatedSubject, body: translated.translatedBody,
                    targetLanguage: motherTongue.aiLanguageCode, tone: "literal", glossary: glossary.isEmpty ? nil : glossary
                ) {
                    backSubj = back.translatedSubject; backBody = back.translatedBody
                }
            } else {
                backSubj = translated.translatedSubject; backBody = translated.translatedBody
            }
            guard !Task.isCancelled else { return }
            draftSubject = translated.translatedSubject; draftBody = translated.translatedBody
            backTranslatedSubject = backSubj; backTranslatedBody = backBody
        } catch {
            guard !Task.isCancelled else { return }
            if !isDemoActive { draftError = error.localizedDescription }
            applyDraft(local)
        }
    }

    private func applyDraft(_ draft: StructuredEntityAiDraftResult) {
        draftSubject = draft.subject; draftBody = draft.body
        backTranslatedSubject = draft.backTranslatedSubject; backTranslatedBody = draft.backTranslatedBody
    }

    private func refreshBackTranslation() async {
        guard !draftBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        if !isAiLive {
            let local = StructuredEntityAiEngine.buildHeuristicActionDraft(
                entity: entity, intent: selectedIntent, targetLanguage: motherTongue,
                userLocaleCode: localeCode, userNote: userNote, isDemo: isDemoActive
            )
            backTranslatedSubject = local.subject; backTranslatedBody = local.body
            return
        }
        isBackTranslating = true
        defer { isBackTranslating = false }
        let glossary = StructuredEntityAiEngine.buildTranslationGlossary(for: entity)
        do {
            let res = try await store.client.aiTranslateText(
                subject: draftSubject, body: draftBody, targetLanguage: motherTongue.aiLanguageCode,
                tone: "literal", glossary: glossary.isEmpty ? nil : glossary
            )
            backTranslatedSubject = res.translatedSubject; backTranslatedBody = res.translatedBody
        } catch {
            draftError = error.localizedDescription
        }
    }

    private func openDraftInCompose() {
        if let onOpenInCompose {
            onOpenInCompose(draftRecipient, draftSubject, draftBody, draftTargetLanguage)
            dismiss(); return
        }
        store.cancelActiveDraftStream()
        let accountId = store.selectedDetail?.summary.accountId ?? store.preferredAccountId
        let bodyWithSig = ComposeSignatureHelper.applyInitialSignature(body: draftBody, signature: store.signatureForAccount(id: accountId))
        store.composeState = ComposeDraftState(
            accountId: accountId, to: draftRecipient.trimmingCharacters(in: .whitespacesAndNewlines),
            cc: "", bcc: "", subject: draftSubject, body: bodyWithSig, inReplyTo: nil, references: [],
            suggestedTranslateLanguage: draftTargetLanguage.translationTargetLanguage
        )
        store.lastComposeError = nil
        dismiss(); openWindow(id: "compose")
        store.showActionToast(l("entity_ai.studio.toast_compose_ready"))
    }

    private func copySnippet(_ value: String, tag: String? = nil, toast: String) {
        #if canImport(AppKit)
        NSPasteboard.general.clearContents(); NSPasteboard.general.setString(value, forType: .string)
        #endif
        store.showActionToast(toast)
        guard let tag else { return }
        copyResetTask?.cancel()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { copiedTag = tag }
        copyResetTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { if copiedTag == tag { copiedTag = nil } }
        }
    }

    private var entityIconName: String {
        switch entity {
        case .bill: "doc.text.fill"
        case .parcel: "shippingbox.fill"
        case .travel(let travel): travel.mode == .flight ? "airplane" : "tram.fill"
        }
    }

    private var entityTitle: String {
        switch entity {
        case .bill(let bill): "\(bill.merchant) · \(bill.formattedAmount)"
        case .parcel(let parcel): "\(StructuredEntityL10n.carrierName(parcel.carrier, localeCode: localeCode)) · \(parcel.trackingNumber)"
        case .travel(let travel): travel.route.map { "\(travel.code) · \($0)" } ?? travel.code
        }
    }

    private var hairlineDivider: some View { Rectangle().fill(palette.borderSubtle).frame(height: 1) }

    private func riskColors(_ level: StructuredEntityRiskLevel) -> (fg: Color, bg: Color) {
        switch level {
        case .clear: (palette.accentSuccess, palette.accentSuccessSoft)
        case .attention: (palette.accentWarning, palette.accentWarningSoft)
        case .urgent: (palette.accentDanger, palette.accentDangerSoft)
        }
    }

    private func l(_ key: String) -> String { StructuredEntityAiL10n.string(key, localeCode: localeCode) }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        String(format: l(key), locale: Locale(identifier: StructuredEntityAiL10n.resolvedLocaleCode(from: localeCode)), arguments: args)
    }
}

private extension View {
    func cardBox(palette: PlumePalette) -> some View {
        self
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }
}
