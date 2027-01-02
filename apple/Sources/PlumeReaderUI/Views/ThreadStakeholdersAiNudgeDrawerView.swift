import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// Targeted cross-language alignment nudge drawer for one stakeholder or a group
/// (e.g. all Blockers & Decision Makers), with glossary injection, back-translation
/// verification, Fact Guard badge, and 1-click Open in Compose.
package struct ThreadStakeholdersAiNudgeDrawerView: View {
    @Bindable package var store: AppStore
    package let detail: MessageDetail
    package let report: ThreadStakeholdersMatrixReport
    package let targetStakeholders: [ThreadStakeholderProfile]
    package let initialIntent: StakeholderNudgeIntent
    package let isDemoActive: Bool
    package let onOpenInCompose: (
        _ to: [String],
        _ cc: [String],
        _ subject: String,
        _ body: String,
        _ targetLanguage: TranslationTargetLanguage
    ) -> Void
    package let onClose: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var intent: StakeholderNudgeIntent = .requestDecision
    @State private var targetLanguage: TranslationTargetLanguage = .en
    @State private var restoreDroppedInCc: Bool = true
    @State private var customNote: String = ""
    @State private var draft: StakeholderNudgeDraft? = nil
    @State private var isGenerating: Bool = false
    @State private var errorMessage: String? = nil
    @State private var isBackTranslationExpanded: Bool = true
    @State private var didCopyBilingual: Bool = false
    @State private var generationTask: Task<Void, Never>? = nil
    @State private var copyResetTask: Task<Void, Never>? = nil

    private var localeCode: String { store.effectiveLocaleCode }
    private var uiLanguage: TranslationTargetLanguage { TranslationTargetLanguage.from(code: localeCode) }
    private var canGenerate: Bool { store.settings.ai.enabled || isDemoActive }

    private var targetIdsSignature: String {
        targetStakeholders.map(\.id).joined(separator: ",") + "|\(initialIntent.rawValue)"
    }

    private var droppedCandidatesToRestore: [ThreadStakeholderProfile] {
        let targetSet = Set(targetStakeholders.map(\.id))
        return report.stakeholders.filter { $0.wasDroppedFromLatest && !targetSet.contains($0.id) }
    }

    private var glossaryParams: [TranslationGlossaryParam] {
        let glossaryStore = TranslationGlossaryStore.shared
        glossaryStore.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
        return glossaryStore.rpcGlossaryParams
    }

    private var sourceFactCorpus: String {
        ([report.consensusSummary, report.recommendedNextStep]
            + targetStakeholders.map(\.stanceSummary)
            + targetStakeholders.flatMap(\.openAsks)
            + (customNote.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? [] : [customNote]))
        .joined(separator: "\n")
    }

    package init(
        store: AppStore,
        detail: MessageDetail,
        report: ThreadStakeholdersMatrixReport,
        targetStakeholders: [ThreadStakeholderProfile],
        initialIntent: StakeholderNudgeIntent,
        isDemoActive: Bool,
        onOpenInCompose: @escaping ([String], [String], String, String, TranslationTargetLanguage) -> Void,
        onClose: @escaping () -> Void
    ) {
        self.store = store
        self.detail = detail
        self.report = report
        self.targetStakeholders = targetStakeholders
        self.initialIntent = initialIntent
        self.isDemoActive = isDemoActive
        self.onOpenInCompose = onOpenInCompose
        self.onClose = onClose
    }

    private func s(_ key: String) -> String {
        ThreadStakeholdersAiL10n.string(key, localeCode: localeCode)
    }

    private func sf(_ key: String, _ args: CVarArg...) -> String {
        ThreadStakeholdersAiL10n.formatArguments(key, localeCode: localeCode, arguments: args)
    }

    package var body: some View {
        VStack(spacing: 0) {
            drawerHeader
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    recipientsStrip
                    controlsSection
                    draftOutputSection
                }
                .padding(PlumeMetrics.space3)
            }
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            drawerFooter
        }
        .background(palette.surfaceCard.opacity(0.75))
        .onAppear { syncTargetDefaultsAndGenerate() }
        .onChange(of: targetIdsSignature) { _, _ in syncTargetDefaultsAndGenerate() }
        .onChange(of: intent) { _, _ in if isDemoActive { triggerGenerate() } }
        .onChange(of: targetLanguage) { _, _ in if isDemoActive { triggerGenerate() } }
        .onDisappear {
            generationTask?.cancel(); generationTask = nil
            copyResetTask?.cancel(); copyResetTask = nil
        }
    }

    // MARK: - Header & Footer

    private var drawerHeader: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "paperplane.circle.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(palette.accentAi)
            Text(s("st_ai.nudge.title"))
                .plumeFont(PlumeTypography.callout)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)
            Spacer(minLength: 4)
            Button { onClose() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(palette.inkSecondary)
                    .frame(width: 22, height: 22)
                    .background(Circle().fill(palette.surfaceSubtle))
            }
            .buttonStyle(.plain)
            .help(s("st_ai.nudge.close_drawer"))
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, 9)
        .background(palette.surfaceSubtle.opacity(0.45))
    }

    private var drawerFooter: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Button { copyBilingualBrief() } label: {
                Label(
                    s(didCopyBilingual ? "st_ai.nudge.copied_bilingual" : "st_ai.nudge.copy_bilingual"),
                    systemImage: didCopyBilingual ? "checkmark" : "doc.on.doc"
                )
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.medium)
                .lineLimit(1)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(draft == nil)

            Spacer(minLength: 4)

            Button { openInCompose() } label: {
                Label(s("st_ai.nudge.open_compose"), systemImage: "paperplane.fill")
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .lineLimit(1)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .disabled(draft == nil)
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, 9)
        .background(palette.surfaceCard)
    }

    // MARK: - Recipients & Controls

    private var recipientsStrip: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(sf("st_ai.nudge.targets_label", Int64(targetStakeholders.count)))
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(palette.inkTertiary)
                Spacer(minLength: 4)
                if !glossaryParams.isEmpty {
                    Text(sf("st_ai.nudge.glossary_badge", Int64(glossaryParams.count)))
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(palette.accentAi)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(palette.accentAiSoft))
                }
            }

            PlumeFlowLayout(horizontalSpacing: 5, verticalSpacing: 5) {
                ForEach(targetStakeholders) { person in
                    HStack(spacing: 4) {
                        Text(person.displayName)
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(palette.inkPrimary)
                        Text(person.formality.compactChipLabel(for: person.detectedLanguage, localeCode: localeCode))
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundStyle(palette.accentPrimary)
                    }
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(palette.surfaceSubtle))
                    .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 0.6))
                }
            }
        }
    }

    private var controlsSection: some View {
        VStack(alignment: .leading, spacing: 9) {
            VStack(alignment: .leading, spacing: 4) {
                Text(s("st_ai.nudge.intent_label"))
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(palette.inkTertiary)
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 5) {
                    ForEach(StakeholderNudgeIntent.allCases) { item in
                        let isSelected = intent == item
                        Button {
                            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                                intent = item
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: item.sfSymbol)
                                    .font(.system(size: 9.5, weight: .semibold))
                                    .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkSecondary)
                                Text(item.localizedTitle(localeCode: localeCode))
                                    .font(.system(size: 10.5, weight: isSelected ? .semibold : .medium))
                                    .foregroundStyle(palette.inkPrimary)
                                    .lineLimit(1)
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 7)
                            .padding(.vertical, 5)
                            .background(
                                PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                                    .fill(isSelected ? palette.accentPrimarySoft : palette.surfaceSubtle.opacity(0.65))
                            )
                            .overlay(
                                PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                                    .strokeBorder(
                                        isSelected ? palette.accentPrimary.opacity(0.45) : palette.borderSubtle,
                                        lineWidth: 0.75
                                    )
                            )
                        }
                        .buttonStyle(.plain)
                        .focusEffectDisabled()
                        .help(item.localizedDescription(localeCode: localeCode))
                    }
                }
            }

            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(s("st_ai.nudge.lang_label"))
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)
                    Picker("", selection: $targetLanguage) {
                        ForEach(TranslationTargetLanguage.allCases) { lang in
                            Text(lang.nativeName).tag(lang)
                        }
                    }
                    .labelsHidden()
                    .controlSize(.small)
                }

                Spacer(minLength: 4)

                if let primary = targetStakeholders.first {
                    Text(sf("st_ai.nudge.lang_auto_hint", primary.detectedLanguage.nativeName))
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(palette.inkSecondary)
                        .padding(.top, 14)
                        .lineLimit(1)
                }
            }

            if !droppedCandidatesToRestore.isEmpty {
                Toggle(
                    sf("st_ai.nudge.restore_cc", Int64(droppedCandidatesToRestore.count)),
                    isOn: $restoreDroppedInCc
                )
                .toggleStyle(.checkbox)
                .controlSize(.mini)
                .font(.system(size: 10.5))
                .foregroundStyle(palette.accentWarning)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(s("st_ai.nudge.note_label"))
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(palette.inkTertiary)
                TextField(s("st_ai.nudge.note_placeholder"), text: $customNote)
                    .textFieldStyle(.plain)
                    .font(.system(size: 11))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.surfaceCard))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }

            Button { triggerGenerate() } label: {
                HStack(spacing: 5) {
                    if isGenerating {
                        ProgressView().controlSize(.mini).scaleEffect(0.72)
                    } else {
                        Image(systemName: "sparkles").font(.system(size: 11, weight: .semibold))
                    }
                    Text(s(draft == nil ? "st_ai.nudge.generate" : "st_ai.nudge.regenerate")).plumeFont(PlumeTypography.caption).fontWeight(.semibold)
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .disabled(isGenerating || !canGenerate)
        }
    }

    // MARK: - Draft Output

    @ViewBuilder
    private var draftOutputSection: some View {
        if isGenerating {
            HStack(spacing: PlumeMetrics.space2) {
                ProgressView().controlSize(.small)
                Text(s("st_ai.nudge.generating"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .center)
            .padding(.vertical, PlumeMetrics.space4)
        } else if let errorMessage {
            VStack(spacing: 6) {
                Text(errorMessage)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.accentDanger)
                    .multilineTextAlignment(.center)
                Button(s("st_ai.studio.retry")) { triggerGenerate() }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, PlumeMetrics.space3)
        } else if let activeDraft = draft {
            let liveCheck = ThreadStakeholdersAiEngine.verifyFactGuard(
                source: sourceFactCorpus,
                generated: "\(activeDraft.subject)\n\(activeDraft.body)"
            )

            VStack(alignment: .leading, spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(s("st_ai.nudge.subject_label"))
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)
                    TextField("", text: Binding(get: { draft?.subject ?? "" }, set: { draft?.subject = $0 }))
                        .textFieldStyle(.plain).font(.system(size: 11.5, weight: .medium))
                        .padding(.horizontal, 8).padding(.vertical, 5)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.surfaceCard))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).strokeBorder(palette.borderSubtle, lineWidth: 1))
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(sf("st_ai.nudge.body_label", activeDraft.targetLanguage.nativeName))
                        .font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.inkTertiary)
                    TextEditor(text: Binding(get: { draft?.body ?? "" }, set: { draft?.body = $0 }))
                        .font(.system(size: 11.5)).scrollContentBackground(.hidden).padding(6)
                        .frame(minHeight: 145, maxHeight: 205)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                }

                if let note = activeDraft.culturalNote, !note.isEmpty {
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: "globe.badge.chevron.backward")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(palette.accentPrimary)
                            .padding(.top, 1)
                        VStack(alignment: .leading, spacing: 1.5) {
                            Text(s("st_ai.nudge.cultural_note"))
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(palette.accentPrimary)
                            Text(note)
                                .font(.system(size: 10.5))
                                .foregroundStyle(palette.inkSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(7)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.accentPrimarySoft.opacity(0.55)))
                }

                if let backTr = activeDraft.backTranslation, !backTr.isEmpty {
                    DisclosureGroup(isExpanded: $isBackTranslationExpanded) {
                        Text(backTr)
                            .font(.system(size: 10.5))
                            .foregroundStyle(palette.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .textSelection(.enabled)
                            .padding(.top, 3)
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "character.bubble")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(palette.accentAi)
                            Text(sf("st_ai.nudge.back_translation_toggle", uiLanguage.nativeName))
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(palette.inkPrimary)
                        }
                    }
                    .padding(7)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft.opacity(0.45)))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.accentAi.opacity(0.22), lineWidth: 0.75))
                }

                factGuardBanner(checkedCount: liveCheck.checkedCount, missing: liveCheck.missingTokens)
            }
        } else {
            Text(canGenerate ? s("st_ai.nudge.empty_hint") : s("st_ai.nudge.ai_disabled"))
                .font(.system(size: 11))
                .foregroundStyle(palette.inkSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, PlumeMetrics.space2)
        }
    }

    private func factGuardBanner(checkedCount: Int, missing: [String]) -> some View {
        let isClean = missing.isEmpty
        let tint = isClean ? palette.accentSuccess : palette.accentWarning
        let label: String = {
            if checkedCount == 0 { return s("st_ai.nudge.fact_guard.none") }
            if isClean { return sf("st_ai.nudge.fact_guard.clean", Int64(checkedCount)) }
            return sf("st_ai.nudge.fact_guard.missing", missing.joined(separator: ", "))
        }()

        return HStack(spacing: 6) {
            Image(systemName: isClean ? "checkmark.shield.fill" : "exclamationmark.triangle.fill")
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(tint)
            Text(label)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(tint)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(7)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle.opacity(0.8)))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 0.75))
    }

    // MARK: - Actions

    private func syncTargetDefaultsAndGenerate() {
        intent = initialIntent
        if let first = targetStakeholders.first {
            targetLanguage = first.detectedLanguage
        } else {
            targetLanguage = report.outputLanguage
        }
        restoreDroppedInCc = !droppedCandidatesToRestore.isEmpty
        if isDemoActive || store.settings.ai.enabled {
            triggerGenerate()
        } else {
            draft = nil
        }
    }

    private func triggerGenerate() {
        generationTask?.cancel()
        errorMessage = nil

        let targets = targetStakeholders
        let chosenIntent = intent
        let chosenLang = targetLanguage
        let note = customNote
        let ccEmails = restoreDroppedInCc ? droppedCandidatesToRestore.map(\.email) : []

        if isDemoActive {
            draft = ThreadStakeholdersAiEngine.demoNudge(
                stakeholders: targets,
                allStakeholders: report.stakeholders,
                report: report,
                intent: chosenIntent,
                targetLanguage: chosenLang,
                customNote: note,
                uiLocale: localeCode
            )
            return
        }

        guard store.settings.ai.enabled else { return }

        let activeGlossary = glossaryParams
        let prompt = ThreadStakeholdersAiEngine.buildNudgePrompt(
            stakeholders: targets, report: report, intent: chosenIntent,
            targetLanguage: chosenLang, uiLocale: localeCode, customNote: note, glossary: activeGlossary
        )
        let corpus = sourceFactCorpus
        let anchorId = detail.summary.id

        isGenerating = true
        generationTask = Task { @MainActor in
            defer { isGenerating = false }
            do {
                let rawSubject: String
                let rawBody: String
                do {
                    let res = try await store.client.aiDraftReply(
                        messageId: anchorId,
                        instruction: prompt,
                        outputLanguage: chosenLang.aiLanguageCode
                    )
                    rawSubject = res.subject
                    rawBody = res.body
                } catch {
                    let completed = try await store.client.aiCompleteText(
                        system: "Stakeholder Nudge Draft",
                        prompt: prompt,
                        scenario: "compose",
                        outputLanguage: chosenLang.aiLanguageCode,
                        responseFormat: "json",
                        glossary: activeGlossary
                    )
                    rawSubject = ""
                    rawBody = completed.text
                }
                guard !Task.isCancelled else { return }

                var parsed = ThreadStakeholdersAiEngine.parseNudgeResponse(
                    rawBody: rawBody, rawSubject: rawSubject, targetEmails: targets.map(\.email),
                    ccEmails: ccEmails, sourceCorpus: corpus, intent: chosenIntent,
                    targetLanguage: chosenLang, usedLiveAi: true
                )

                if (parsed.backTranslation ?? "").isEmpty && chosenLang != uiLanguage {
                    if let back = try? await store.client.aiTranslateText(
                        subject: parsed.subject,
                        body: parsed.body,
                        targetLanguage: uiLanguage.aiLanguageCode,
                        tone: "natural",
                        glossary: activeGlossary
                    ), !Task.isCancelled {
                        let backBody = back.translatedBody.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !backBody.isEmpty {
                            parsed = StakeholderNudgeDraft(
                                targetEmails: parsed.targetEmails, ccEmails: parsed.ccEmails,
                                targetLanguage: parsed.targetLanguage, intent: parsed.intent,
                                subject: parsed.subject, body: parsed.body, backTranslation: backBody,
                                factGuardMissingTokens: parsed.factGuardMissingTokens,
                                factGuardCheckedCount: parsed.factGuardCheckedCount,
                                culturalNote: parsed.culturalNote, usedLiveAi: parsed.usedLiveAi,
                                isDemo: parsed.isDemo, generatedAt: parsed.generatedAt
                            )
                        }
                    }
                }
                guard !Task.isCancelled else { return }
                draft = parsed
            } catch {
                guard !Task.isCancelled else { return }
                errorMessage = error.localizedDescription
            }
        }
    }

    private func copyBilingualBrief() {
        guard let activeDraft = draft else { return }
        var text = "\(activeDraft.subject)\n\n\(activeDraft.body)"
        if let back = activeDraft.backTranslation, !back.isEmpty {
            text += "\n\n---\n\(back)"
        }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)

        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { didCopyBilingual = true }
        copyResetTask?.cancel()
        copyResetTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.6))
            guard !Task.isCancelled else { return }
            PlumeMotion.perform(PlumeMotion.hover, reduceMotion: reduceMotion) { didCopyBilingual = false }
        }
    }

    private func openInCompose() {
        guard let activeDraft = draft else { return }
        let ccEmails = restoreDroppedInCc ? droppedCandidatesToRestore.map(\.email) : []
        onOpenInCompose(
            activeDraft.targetEmails,
            ccEmails,
            activeDraft.subject,
            activeDraft.body,
            activeDraft.targetLanguage
        )
    }
}
