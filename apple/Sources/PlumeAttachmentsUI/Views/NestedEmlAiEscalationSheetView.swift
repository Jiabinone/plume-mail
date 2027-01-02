import AppKit
import PlumeAppCore
import PlumeAttachmentsKit
import PlumeClient
import PlumeModels
import SwiftUI

/// Dedicated 740×580 Atelier modal sheet for drafting cross-language replies,
/// internal escalations, compliance/security reports, or out-of-band verification requests
/// backed by nested `.eml` evidence, native back-translation, and Evidence Fact Guard.
package struct NestedEmlAiEscalationSheetView: View {
    @Bindable package var store: AppStore
    package let item: IndexedAttachmentItem
    package let inspection: NestedEmlInspection
    package let brief: NestedEmlAiForensicBrief?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.plumePalette) private var palette
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings

    @State private var intent: NestedEmlEscalationIntent
    @State private var tone: NestedEmlEscalationTone = .executive
    @State private var targetLanguage: TranslationTargetLanguage
    @State private var detectedLanguage: TranslationTargetLanguage
    @State private var selectedFactIds: Set<String>

    @State private var draft: NestedEmlEscalationDraft?
    @State private var isGenerating = false
    @State private var errorMessage: String?
    @State private var feedbackText: String?
    @State private var generationTask: Task<Void, Never>?

    private var localeCode: String { store.effectiveLocaleCode }
    private var nativeLanguage: TranslationTargetLanguage { TranslationTargetLanguage.from(code: localeCode) }
    private var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode }
    private var isAiLive: Bool { store.settings.ai.enabled }
    private var allFacts: [NestedEmlAiExtractedFact] { brief?.facts ?? [] }

    @MainActor
    package init(
        store: AppStore,
        item: IndexedAttachmentItem,
        inspection: NestedEmlInspection,
        brief: NestedEmlAiForensicBrief?,
        preselectedFactIds: Set<String>
    ) {
        self.store = store
        self.item = item
        self.inspection = inspection
        self.brief = brief

        let detected = brief.map { TranslationTargetLanguage.from(code: $0.detectedSourceLanguage) }
            ?? NestedEmlAiEngine.detectSourceLanguage(for: inspection)
        let uiLang = TranslationTargetLanguage.from(code: store.effectiveLocaleCode)

        let hasCriticalSignals = inspection.security.replyToMismatch
            || !inspection.security.suspiciousHostHints.isEmpty
            || (brief?.riskLevel.sortRank ?? 0) >= 2
        let defaultIntent: NestedEmlEscalationIntent = hasCriticalSignals ? .securityReport : .replyOriginal
        let defaultTargetLang: TranslationTargetLanguage = (defaultIntent == .replyOriginal || defaultIntent == .requestClarification)
            ? detected
            : uiLang

        self._detectedLanguage = State(initialValue: detected)
        self._intent = State(initialValue: defaultIntent)
        self._targetLanguage = State(initialValue: defaultTargetLang)
        let fallbackSelection = Set((brief?.facts ?? []).prefix(4).map(\.id))
        self._selectedFactIds = State(initialValue: preselectedFactIds.isEmpty ? fallbackSelection : preselectedFactIds)
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)
            HStack(spacing: 0) {
                leftConfigColumn.frame(width: 248)
                Rectangle().fill(palette.borderSubtle).frame(width: 1)
                rightDraftColumn
            }
            Divider().overlay(palette.borderSubtle)
            footerBar
        }
        .frame(width: 740, height: 580)
        .background(palette.canvasDetail)
        .onAppear {
            if draft == nil { generateDraft() }
        }
        .onChange(of: intent) { _, newIntent in
            switch newIntent {
            case .replyOriginal, .requestClarification:
                targetLanguage = detectedLanguage
            case .internalEscalation, .securityReport:
                targetLanguage = nativeLanguage
            }
        }
        .onDisappear {
            generationTask?.cancel()
            generationTask = nil
        }
        .onExitCommand { dismiss() }
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.35 : 0.22), lineWidth: 1)
                Image(systemName: "envelope.badge.shield.half.filled")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                Text(l("nested_eml_ai.escalation.title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                Text("\(inspection.fileName) · \(l("nested_eml_ai.escalation.subtitle"))")
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            PlumeIconButton(
                systemImage: "xmark",
                size: 24,
                iconSize: 10.5,
                helpText: l("nested_eml_ai.escalation.close"),
                accessibilityLabelText: l("nested_eml_ai.escalation.close")
            ) { dismiss() }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
    }

    // MARK: - Left Configuration Column

    private var leftConfigColumn: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    intentSection
                    Divider().overlay(palette.borderSubtle)
                    languageAndToneSection
                    Divider().overlay(palette.borderSubtle)
                    evidenceFactsSection
                }
                .padding(PlumeMetrics.space3)
            }
            Divider().overlay(palette.borderSubtle)
            Button(action: generateDraft) {
                HStack(spacing: 6) {
                    if isGenerating {
                        ProgressView().controlSize(.small)
                    } else {
                        Image(systemName: "sparkles").font(.system(size: 11.5, weight: .semibold))
                    }
                    Text(draft == nil ? l("nested_eml_ai.escalation.generate") : l("nested_eml_ai.escalation.regenerate"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                }
                .foregroundStyle(palette.inkOnAccent)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAi))
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
            .disabled(isGenerating)
            .padding(PlumeMetrics.space3)
        }
        .background(palette.canvasList)
    }

    private var intentSection: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(l("nested_eml_ai.escalation.intent_heading"))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkTertiary)
                .textCase(.uppercase)

            ForEach(NestedEmlEscalationIntent.allCases) { option in
                let isSelected = intent == option
                let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                Button { intent = option } label: {
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: option.sfSymbolName)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(isSelected ? palette.accentAi : palette.inkSecondary)
                            .padding(.top, 1)
                        VStack(alignment: .leading, spacing: 1.5) {
                            Text(l(option.l10nKey))
                                .plumeFont(PlumeTypography.timestamp)
                                .fontWeight(.semibold)
                                .foregroundStyle(palette.inkPrimary)
                            Text(l(option.descL10nKey))
                                .font(.system(size: 10))
                                .foregroundStyle(palette.inkSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(7)
                    .background(shape.fill(isSelected ? palette.accentAiSoft : palette.surfaceCard))
                    .overlay(shape.strokeBorder(isSelected ? palette.accentAi.opacity(0.45) : palette.borderSubtle, lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var languageAndToneSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text(l("nested_eml_ai.escalation.language_heading"))
                        .plumeFont(PlumeTypography.sectionHeader)
                        .foregroundStyle(palette.inkTertiary)
                        .textCase(.uppercase)
                    Spacer()
                    Text(lf("nested_eml_ai.escalation.detected_hint", detectedLanguage.nativeName))
                        .font(.system(size: 10))
                        .foregroundStyle(palette.inkTertiary)
                }
                Picker("", selection: $targetLanguage) {
                    ForEach(TranslationTargetLanguage.allCases) { lang in
                        Text(lang.nativeName).tag(lang)
                    }
                }
                .labelsHidden()
                .controlSize(.small)
                .frame(maxWidth: .infinity)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(l("nested_eml_ai.escalation.tone_heading"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkTertiary)
                    .textCase(.uppercase)

                AttachmentFlowLayout(horizontalSpacing: 5, verticalSpacing: 5) {
                    ForEach(NestedEmlEscalationTone.allCases) { option in
                        let active = tone == option
                        Button { tone = option } label: {
                            Text(l(option.l10nKey))
                                .font(.system(size: 10.5, weight: active ? .semibold : .medium))
                                .foregroundStyle(active ? palette.accentAi : palette.inkSecondary)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3.5)
                                .background(Capsule().fill(active ? palette.accentAiSoft : palette.surfaceCard))
                                .overlay(Capsule().strokeBorder(active ? palette.accentAi.opacity(0.4) : palette.borderSubtle, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var evidenceFactsSection: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(lf("nested_eml_ai.escalation.facts_heading", Int64(selectedFactIds.count), Int64(allFacts.count)))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkTertiary)
                    .textCase(.uppercase)
                Spacer()
                if !allFacts.isEmpty {
                    Button(l("nested_eml_ai.escalation.select_all")) {
                        selectedFactIds = Set(allFacts.map(\.id))
                    }
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
                    .buttonStyle(.plain)
                    Button(l("nested_eml_ai.escalation.clear_all")) {
                        selectedFactIds.removeAll()
                    }
                    .font(.system(size: 10))
                    .foregroundStyle(palette.inkSecondary)
                    .buttonStyle(.plain)
                }
            }

            if allFacts.isEmpty {
                Text(l("nested_eml_ai.escalation.no_facts"))
                    .font(.system(size: 10.5))
                    .foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                ForEach(allFacts) { fact in
                    let isOn = selectedFactIds.contains(fact.id)
                    Toggle(isOn: Binding(
                        get: { isOn },
                        set: { checked in
                            if checked { selectedFactIds.insert(fact.id) }
                            else { selectedFactIds.remove(fact.id) }
                        }
                    )) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(fact.label)
                                .plumeFont(PlumeTypography.timestamp)
                                .fontWeight(.medium)
                                .foregroundStyle(palette.inkPrimary)
                                .lineLimit(1)
                            Text(fact.verbatimValue)
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundStyle(palette.inkSecondary)
                                .lineLimit(1)
                        }
                    }
                    .toggleStyle(.checkbox)
                    .controlSize(.small)
                }
            }
        }
    }

    // MARK: - Right Draft & Verification Column

    @ViewBuilder
    private var rightDraftColumn: some View {
        if isGenerating {
            VStack(spacing: PlumeMetrics.space3) {
                ProgressView().controlSize(.regular)
                Text(l("nested_eml_ai.escalation.generating"))
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkSecondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let errorMessage {
            VStack(spacing: PlumeMetrics.space3) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 24))
                    .foregroundStyle(palette.accentDanger)
                Text(errorMessage)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 340)
                Button(l("nested_eml_ai.drawer.retry"), action: generateDraft)
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if draft != nil {
            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    if !isDemoActive && !isAiLive {
                        HStack(spacing: 8) {
                            Image(systemName: "cpu").font(.system(size: 11.5)).foregroundStyle(palette.accentWarning)
                            Text(l("nested_eml_ai.ai_disabled.banner")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkPrimary)
                            Spacer()
                            Button(l("nested_eml_ai.ai_disabled.open_settings")) {
                                store.selectedSettingsTab = .ai
                                dismiss()
                                openSettings()
                            }
                            .plumeFont(PlumeTypography.timestamp).fontWeight(.semibold)
                            .foregroundStyle(palette.accentPrimary).buttonStyle(.plain)
                        }
                        .padding(8)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentWarningSoft))
                    }

                    targetDraftCard
                    backTranslationCard
                    factGuardCard
                }
                .padding(PlumeMetrics.space4)
            }
        }
    }

    private var targetDraftCard: some View {
        let recipientBinding = Binding<String>(
            get: { draft?.recipientSuggestion ?? "" },
            set: { newVal in draft?.recipientSuggestion = newVal }
        )
        let subjectBinding = Binding<String>(
            get: { draft?.subject ?? "" },
            set: { newVal in
                guard var current = draft else { return }
                current.subject = newVal
                current.factGuard = recomputeFactGuard(subject: newVal, body: current.body)
                draft = current
            }
        )
        let bodyBinding = Binding<String>(
            get: { draft?.body ?? "" },
            set: { newVal in
                guard var current = draft else { return }
                current.body = newVal
                current.factGuard = recomputeFactGuard(subject: current.subject, body: newVal)
                draft = current
            }
        )

        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(lf("nested_eml_ai.escalation.draft_heading", targetLanguage.nativeName))
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                Spacer()
                if let feedbackText {
                    Text(feedbackText)
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.accentSuccess)
                }
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(l("nested_eml_ai.escalation.recipient_label"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                TextField(l("nested_eml_ai.escalation.recipient_placeholder"), text: recipientBinding)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12, design: .monospaced))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5.5)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.canvasDetail))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                if inspection.security.replyToMismatch && (intent == .replyOriginal || intent == .requestClarification) {
                    HStack(spacing: 4) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(palette.accentWarning)
                        Text(l("nested_eml_ai.escalation.reply_to_warning"))
                            .font(.system(size: 10))
                            .foregroundStyle(palette.accentWarning)
                    }
                }
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(l("nested_eml_ai.escalation.subject_label"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                TextField("", text: subjectBinding)
                    .textFieldStyle(.plain)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5.5)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.canvasDetail))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(l("nested_eml_ai.escalation.body_label"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                TextEditor(text: bodyBinding)
                    .font(.system(size: 12.5))
                    .scrollContentBackground(.hidden)
                    .padding(6)
                    .frame(minHeight: 145)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.canvasDetail))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
        }
        .padding(PlumeMetrics.space3)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private var backTranslationCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: "character.book.closed")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
                Text(lf("nested_eml_ai.escalation.back_heading", nativeLanguage.nativeName))
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                Spacer()
                Text(l("nested_eml_ai.escalation.back_hint"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
            }

            if let draft {
                Text(draft.backTranslationSubject)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                    .textSelection(.enabled)
                Text(draft.backTranslationBody)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
        }
        .padding(PlumeMetrics.space3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceSubtle))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private var factGuardCard: some View {
        let result = draft?.factGuard ?? NestedEmlFactGuardResult()
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: "checkmark.shield.fill")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(result.allPreserved ? palette.accentSuccess : palette.accentWarning)
                Text(l("nested_eml_ai.escalation.guard_heading"))
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                Spacer()
                if result.totalCount > 0 {
                    Text(lf("nested_eml_ai.escalation.guard_summary", Int64(result.preservedCount), Int64(result.totalCount)))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(result.allPreserved ? palette.accentSuccess : palette.accentWarning)
                        .monospacedDigit()
                }
            }

            if result.items.isEmpty {
                Text(l("nested_eml_ai.escalation.guard_empty"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
            } else {
                AttachmentFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                    ForEach(result.items) { guardItem in
                        let fg = guardItem.isPreserved ? palette.accentSuccess : palette.accentWarning
                        let bg = guardItem.isPreserved ? palette.accentSuccessSoft : palette.accentWarningSoft
                        HStack(spacing: 4) {
                            Image(systemName: guardItem.isPreserved ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                                .font(.system(size: 10))
                            Text(guardItem.token)
                                .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                                .lineLimit(1)
                            Text("· \(l(guardItem.isPreserved ? "nested_eml_ai.escalation.guard_preserved" : "nested_eml_ai.escalation.guard_missing"))")
                                .font(.system(size: 9.5, weight: .medium))
                        }
                        .foregroundStyle(fg)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3.5)
                        .background(Capsule().fill(bg))
                    }
                }
            }
        }
        .padding(PlumeMetrics.space3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Footer

    private var footerBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Button(action: copyDraft) {
                Label(l("nested_eml_ai.escalation.copy_draft"), systemImage: "doc.on.doc")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(draft == nil)

            Spacer()

            Button(l("nested_eml_ai.escalation.close")) { dismiss() }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))

            Button(action: openInCompose) {
                Label(l("nested_eml_ai.escalation.open_compose"), systemImage: "square.and.pencil")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .disabled(draft == nil)
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasList)
    }

    // MARK: - Generation & Handoff

    private var chosenFacts: [NestedEmlAiExtractedFact] {
        allFacts.filter { selectedFactIds.contains($0.id) }
    }

    private func recomputeFactGuard(subject: String, body: String) -> NestedEmlFactGuardResult {
        NestedEmlAiEngine.verifyEvidenceFacts(
            draftSubject: subject,
            draftBody: body,
            inspection: inspection,
            selectedFacts: chosenFacts
        )
    }

    private func generateDraft() {
        generationTask?.cancel()
        errorMessage = nil
        feedbackText = nil

        let selected = chosenFacts
        let curIntent = intent
        let curTone = tone
        let targetLang = targetLanguage
        let nativeLang = nativeLanguage

        if isDemoActive || !isAiLive {
            draft = NestedEmlAiEngine.demoEscalationDraft(
                inspection: inspection,
                brief: brief,
                selectedFacts: selected,
                intent: curIntent,
                tone: curTone,
                targetLanguage: targetLang,
                nativeLanguage: nativeLang
            )
            return
        }

        let prompt = NestedEmlAiEngine.buildEscalationPrompt(
            inspection: inspection,
            brief: brief,
            selectedFacts: selected,
            intent: curIntent,
            tone: curTone,
            targetLanguage: targetLang,
            nativeLanguage: nativeLang
        )
        let anchorId = !item.messageId.isEmpty ? item.messageId : (store.messages.first?.id ?? "")
        let fallbackSubj = "Re: \(inspection.message.subject.isEmpty ? inspection.fileName : inspection.message.subject)"

        isGenerating = true
        generationTask = Task { @MainActor in
            defer {
                if !Task.isCancelled { isGenerating = false }
            }
            do {
                if !anchorId.isEmpty {
                    let res = try await store.client.aiDraftReply(
                        messageId: anchorId,
                        instruction: prompt,
                        outputLanguage: targetLang.aiLanguageCode
                    )
                    guard !Task.isCancelled else { return }
                    if var parsed = NestedEmlAiEngine.parseEscalationDraft(
                        raw: res.body,
                        fallbackSubject: res.subject.isEmpty ? fallbackSubj : res.subject,
                        inspection: inspection,
                        selectedFacts: selected,
                        intent: curIntent,
                        tone: curTone,
                        targetLanguage: targetLang,
                        nativeLanguage: nativeLang
                    ) {
                        if parsed.backTranslationBody == parsed.body && targetLang != nativeLang,
                           let bt = try? await store.client.aiTranslateText(
                               subject: parsed.subject,
                               body: parsed.body,
                               targetLanguage: nativeLang.aiLanguageCode
                           ) {
                            if !bt.translatedSubject.isEmpty { parsed.backTranslationSubject = bt.translatedSubject }
                            if !bt.translatedBody.isEmpty { parsed.backTranslationBody = bt.translatedBody }
                        }
                        guard !Task.isCancelled else { return }
                        draft = parsed
                        return
                    }
                }

                // Fallback: translate template draft when anchorId missing or non-JSON reply
                var fallback = NestedEmlAiEngine.demoEscalationDraft(
                    inspection: inspection,
                    brief: brief,
                    selectedFacts: selected,
                    intent: curIntent,
                    tone: curTone,
                    targetLanguage: targetLang,
                    nativeLanguage: nativeLang
                )
                if let tr = try? await store.client.aiTranslateText(
                    subject: fallback.subject,
                    body: fallback.body,
                    targetLanguage: targetLang.aiLanguageCode
                ) {
                    if !tr.translatedSubject.isEmpty { fallback.subject = tr.translatedSubject }
                    if !tr.translatedBody.isEmpty { fallback.body = tr.translatedBody }
                    fallback.factGuard = NestedEmlAiEngine.verifyEvidenceFacts(
                        draftSubject: fallback.subject,
                        draftBody: fallback.body,
                        inspection: inspection,
                        selectedFacts: selected
                    )
                }
                guard !Task.isCancelled else { return }
                draft = fallback
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled else { return }
                errorMessage = error.localizedDescription
            }
        }
    }

    private func copyDraft() {
        guard let draft else { return }
        let payload = "To: \(draft.recipientSuggestion)\nSubject: \(draft.subject)\n\n\(draft.body)"
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(payload, forType: .string)
        feedbackText = l("nested_eml_ai.escalation.copied")
    }

    private func openInCompose() {
        guard let activeDraft = draft else { return }
        store.prepareNewCompose()
        let acctId = store.composeState.accountId.isEmpty
            ? (store.accounts.first?.id ?? "")
            : store.composeState.accountId
        store.composeState.to = activeDraft.recipientSuggestion.trimmingCharacters(in: .whitespacesAndNewlines)
        store.composeState.subject = activeDraft.subject
        store.composeState.body = ComposeSignatureHelper.applyInitialSignature(
            body: activeDraft.body,
            signature: store.signatureForAccount(id: acctId, context: .reply)
        )
        store.composeState.suggestedTranslateLanguage = activeDraft.targetLanguage
        store.lastComposeError = nil
        openWindow(id: "compose")
        dismiss()
        store.showActionToast(l("nested_eml_ai.escalation.toast_compose"))
    }

    private func l(_ key: String) -> String { NestedEmlAiL10n.string(key, localeCode: localeCode) }
    private func lf(_ key: String, _ args: CVarArg...) -> String {
        String(format: NestedEmlAiL10n.string(key, localeCode: localeCode), locale: Locale(identifier: localeCode), arguments: args)
    }
}
