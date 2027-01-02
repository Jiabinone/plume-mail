import AppKit
import PlumeAppCore
import PlumeAttachmentsKit
import PlumeClient
import PlumeModels
import SwiftUI

/// Dedicated 820×580 Atelier sheet for generating culturally calibrated cross-language
/// sign-off, pushback, clarification, or internal escalation emails with back-translation
/// verification and Factual Preservation Guard.
package struct AttachmentDiffAiSignOffSheetView: View {
    @Bindable package var store: AppStore
    package let older: IndexedAttachmentItem
    package let newer: IndexedAttachmentItem
    package let aiReport: AttachmentDiffAiReport

    @Environment(\.dismiss) private var dismiss
    @Environment(\.plumePalette) private var palette
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings

    @State private var intent: AttachmentDiffSignOffIntent
    @State private var tone: AttachmentDiffSignOffTone = .collaborative
    @State private var targetLanguage: TranslationTargetLanguage
    @State private var detectedLanguage: TranslationTargetLanguage
    @State private var selectedChangeIds: Set<String>

    @State private var draft: AttachmentDiffSignOffDraft? = nil
    @State private var isGenerating: Bool = false
    @State private var errorMessage: String? = nil
    @State private var feedbackBannerText: String? = nil
    @State private var generationTask: Task<Void, Never>? = nil

    private var localeCode: String { store.effectiveLocaleCode }
    private var nativeLanguage: TranslationTargetLanguage { TranslationTargetLanguage.from(code: localeCode) }
    private var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode }
    private var isAiLive: Bool { store.settings.ai.enabled }

    package init(
        store: AppStore,
        older: IndexedAttachmentItem,
        newer: IndexedAttachmentItem,
        aiReport: AttachmentDiffAiReport
    ) {
        self.store = store
        self.older = older
        self.newer = newer
        self.aiReport = aiReport

        let detected = TranslationTargetLanguage.from(code: aiReport.detectedSourceLanguage)
        self._detectedLanguage = State(initialValue: detected)
        self._targetLanguage = State(initialValue: detected)
        let defaultIntent: AttachmentDiffSignOffIntent = (aiReport.overallRisk == .high || aiReport.overallRisk == .critical)
            ? .requestEdits
            : .approveAsRevised
        self._intent = State(initialValue: defaultIntent)
        let topIds = aiReport.changes.prefix(3).map(\.id)
        self._selectedChangeIds = State(initialValue: Set(topIds))
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)
            HStack(spacing: 0) {
                leftConfigColumn.frame(width: 270)
                Rectangle().fill(palette.borderSubtle).frame(width: 1)
                rightDraftColumn
            }
            Divider().overlay(palette.borderSubtle)
            footerBar
        }
        .frame(width: 820, height: 580)
        .background(palette.canvasDetail)
        .onAppear {
            if draft == nil {
                generateDraft()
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
                Text(l("diff_ai.signoff.title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                Text("\(older.filename) → \(newer.filename) · \(l("diff_ai.signoff.subtitle"))")
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            PlumeIconButton(
                systemImage: "xmark",
                size: 24,
                iconSize: 10.5,
                helpText: l("diff_ai.signoff.close"),
                accessibilityLabelText: l("diff_ai.signoff.close")
            ) { dismiss() }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
    }

    // MARK: - Left Configuration Column (270pt)

    private var leftConfigColumn: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    intentSection
                    Divider().overlay(palette.borderSubtle)
                    languageAndToneSection
                    Divider().overlay(palette.borderSubtle)
                    citedChangesSection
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
                    Text(draft == nil ? l("diff_ai.signoff.generate") : l("diff_ai.signoff.regenerate"))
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
        VStack(alignment: .leading, spacing: 6) {
            Text(l("diff_ai.signoff.intent_heading"))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkTertiary)
                .textCase(.uppercase)

            ForEach(AttachmentDiffSignOffIntent.allCases) { item in
                let isSelected = intent == item
                let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                Button { intent = item } label: {
                    HStack(alignment: .top, spacing: 7) {
                        Image(systemName: item.sfSymbolName)
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(isSelected ? palette.accentAi : palette.inkSecondary)
                            .padding(.top, 1)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(l(item.l10nKey))
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(.semibold)
                                .foregroundStyle(palette.inkPrimary)
                            Text(l(item.descL10nKey))
                                .plumeFont(PlumeTypography.timestamp)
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
                .focusEffectDisabled()
            }
        }
    }

    private var languageAndToneSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text(l("diff_ai.signoff.language_heading"))
                        .plumeFont(PlumeTypography.sectionHeader)
                        .foregroundStyle(palette.inkTertiary)
                        .textCase(.uppercase)
                    Spacer()
                    Text(lf("diff_ai.signoff.detected_hint", detectedLanguage.nativeName))
                        .plumeFont(PlumeTypography.timestamp)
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
                Text(l("diff_ai.signoff.tone_heading"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkTertiary)
                    .textCase(.uppercase)

                AttachmentFlowLayout(horizontalSpacing: 5, verticalSpacing: 5) {
                    ForEach(AttachmentDiffSignOffTone.allCases) { t in
                        let active = tone == t
                        Button { tone = t } label: {
                            Text(l(t.l10nKey))
                                .plumeFont(PlumeTypography.timestamp)
                                .fontWeight(active ? .semibold : .medium)
                                .foregroundStyle(active ? palette.accentAi : palette.inkSecondary)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(Capsule().fill(active ? palette.accentAiSoft : palette.surfaceCard))
                                .overlay(Capsule().strokeBorder(active ? palette.accentAi.opacity(0.4) : palette.borderSubtle, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var citedChangesSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(lf("diff_ai.signoff.cite_heading", Int64(selectedChangeIds.count), Int64(aiReport.changes.count)))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkTertiary)
                    .textCase(.uppercase)
                Spacer()
                if !aiReport.changes.isEmpty {
                    Button(l("diff_ai.signoff.select_all")) {
                        selectedChangeIds = Set(aiReport.changes.map(\.id))
                    }
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.accentPrimary)
                    .buttonStyle(.plain)
                    Button(l("diff_ai.signoff.clear_all")) {
                        selectedChangeIds.removeAll()
                    }
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                    .buttonStyle(.plain)
                }
            }

            if aiReport.changes.isEmpty {
                Text(l("diff_ai.signoff.no_cited_changes"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                ForEach(aiReport.changes) { ch in
                    let isOn = selectedChangeIds.contains(ch.id)
                    Toggle(isOn: Binding(
                        get: { isOn },
                        set: { checked in
                            if checked { selectedChangeIds.insert(ch.id) }
                            else { selectedChangeIds.remove(ch.id) }
                        }
                    )) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(ch.title)
                                .plumeFont(PlumeTypography.timestamp)
                                .fontWeight(.medium)
                                .foregroundStyle(palette.inkPrimary)
                                .lineLimit(2)
                            Text(l(ch.riskLevel.l10nKey))
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(ch.riskLevel.sortRank >= 2 ? palette.accentDanger : palette.accentWarning)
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
                Text(l("diff_ai.signoff.generating"))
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
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkSecondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 360)
                Button(l("diff_ai.drawer.retry"), action: generateDraft)
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if draft != nil {
            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    if !isAiLive && !isDemoActive {
                        HStack(spacing: 8) {
                            Image(systemName: "cpu").font(.system(size: 11.5)).foregroundStyle(palette.accentWarning)
                            Text(l("diff_ai.heuristic.notice")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkPrimary)
                            Spacer()
                            Button(l("diff_ai.heuristic.open_settings")) {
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
                    factualGuardCard
                }
                .padding(PlumeMetrics.space4)
            }
        } else {
            AttachmentsHubEmptyState(
                icon: "envelope.badge.shield.half.filled",
                title: l("diff_ai.signoff.empty_title"),
                subtitle: l("diff_ai.signoff.empty_subtitle")
            )
        }
    }

    private var targetDraftCard: some View {
        let subjectBinding = Binding<String>(
            get: { draft?.subject ?? "" },
            set: { newVal in
                guard var current = draft else { return }
                current.subject = newVal
                current.factualChecks = recomputeFactualChecks(subject: newVal, body: current.body)
                draft = current
            }
        )
        let bodyBinding = Binding<String>(
            get: { draft?.body ?? "" },
            set: { newVal in
                guard var current = draft else { return }
                current.body = newVal
                current.factualChecks = recomputeFactualChecks(subject: current.subject, body: newVal)
                draft = current
            }
        )

        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(lf("diff_ai.signoff.draft_card_title", targetLanguage.nativeName))
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                Spacer()
                if let feedbackBannerText {
                    Text(feedbackBannerText)
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.accentSuccess)
                }
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(l("diff_ai.signoff.subject_label"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                TextField("", text: subjectBinding)
                    .textFieldStyle(.plain)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.canvasDetail))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(l("diff_ai.signoff.body_label"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                TextEditor(text: bodyBinding)
                    .font(.system(size: 12.5))
                    .scrollContentBackground(.hidden)
                    .padding(6)
                    .frame(minHeight: 150)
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
                Text(lf("diff_ai.signoff.back_card_title", nativeLanguage.nativeName))
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                Spacer()
                Text(l("diff_ai.signoff.back_card_hint"))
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
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(PlumeMetrics.space3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceSubtle))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private var factualGuardCard: some View {
        let checks = draft?.factualChecks ?? []
        let preservedCount = checks.filter(\.isPreserved).count

        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: "checkmark.shield.fill")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(palette.accentSuccess)
                Text(l("diff_ai.factual.heading"))
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                Spacer()
                if !checks.isEmpty {
                    Text(lf("diff_ai.factual.summary", Int64(preservedCount), Int64(checks.count)))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(preservedCount == checks.count ? palette.accentSuccess : palette.accentWarning)
                        .monospacedDigit()
                }
            }

            if checks.isEmpty {
                Text(l("diff_ai.factual.empty"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
            } else {
                AttachmentFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                    ForEach(checks) { item in
                        let fg = item.isPreserved ? palette.accentSuccess : palette.accentWarning
                        let bg = item.isPreserved ? palette.accentSuccessSoft : palette.accentWarningSoft
                        HStack(spacing: 4) {
                            Image(systemName: item.isPreserved ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                                .font(.system(size: 10))
                            Text(item.token)
                                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            Text("· \(l(item.isPreserved ? "diff_ai.factual.preserved" : "diff_ai.factual.missing"))")
                                .font(.system(size: 10, weight: .medium))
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
            Button(action: copyEmail) {
                Label(l("diff_ai.signoff.copy_email"), systemImage: "doc.on.doc")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(draft == nil)

            Button(action: copyBilingualNote) {
                Label(l("diff_ai.signoff.copy_bilingual"), systemImage: "text.badge.checkmark")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(draft == nil)

            Spacer()

            Button(l("diff_ai.signoff.close")) { dismiss() }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))

            Button(action: openInCompose) {
                Label(l("diff_ai.signoff.open_compose"), systemImage: "square.and.pencil")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .disabled(draft == nil)
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasList)
    }

    // MARK: - Actions & AI Generation

    private var chosenChanges: [AttachmentDiffSemanticChange] {
        aiReport.changes.filter { selectedChangeIds.contains($0.id) }
    }

    private func recomputeFactualChecks(subject: String, body: String) -> [AttachmentDiffFactualCheckItem] {
        let sources = chosenChanges.flatMap { [$0.oldExcerpt, $0.newExcerpt, $0.recommendedAction] }
        return AttachmentDiffAiEngine.verifyFactualPreservation(sourceTexts: sources, draftText: "\(subject)\n\(body)")
    }

    private func generateDraft() {
        generationTask?.cancel()
        errorMessage = nil
        feedbackBannerText = nil

        let selected = chosenChanges
        let currentIntent = intent
        let currentTone = tone
        let targetLang = targetLanguage
        let nativeLang = nativeLanguage

        if isDemoActive || !isAiLive {
            draft = AttachmentDiffAiEngine.demoSignOffDraft(
                older: older,
                newer: newer,
                aiReport: aiReport,
                selectedChanges: selected,
                intent: currentIntent,
                tone: currentTone,
                targetLanguage: targetLang,
                nativeLanguage: nativeLang
            )
            return
        }

        let prompt = AttachmentDiffAiEngine.buildSignOffPrompt(
            older: older,
            newer: newer,
            aiReport: aiReport,
            selectedChanges: selected,
            intent: currentIntent,
            tone: currentTone,
            targetLanguage: targetLang,
            nativeLanguage: nativeLang
        )
        let sourceTexts = selected.flatMap { [$0.oldExcerpt, $0.newExcerpt, $0.recommendedAction] }
        let anchorId = !newer.messageId.isEmpty ? newer.messageId : (store.messages.first?.id ?? "")
        let fallbackSubj = "Re: \(newer.subject.isEmpty ? newer.filename : newer.subject)"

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
                    if let parsed = AttachmentDiffAiEngine.parseSignOffResponse(
                        res.body,
                        fallbackSubject: res.subject.isEmpty ? fallbackSubj : res.subject,
                        selectedChanges: selected,
                        intent: currentIntent,
                        tone: currentTone,
                        targetLanguage: targetLang,
                        sourceTexts: sourceTexts
                    ) {
                        draft = parsed
                        return
                    }
                }

                // Fallback: translate template draft if anchorId missing or non-JSON reply
                let baseDraft = AttachmentDiffAiEngine.demoSignOffDraft(
                    older: older,
                    newer: newer,
                    aiReport: aiReport,
                    selectedChanges: selected,
                    intent: currentIntent,
                    tone: currentTone,
                    targetLanguage: targetLang,
                    nativeLanguage: nativeLang
                )
                if let translated = try? await store.client.aiTranslateText(
                    subject: baseDraft.subject,
                    body: baseDraft.body,
                    targetLanguage: targetLang.aiLanguageCode
                ) {
                    var updated = baseDraft
                    if !translated.translatedSubject.isEmpty { updated.subject = translated.translatedSubject }
                    if !translated.translatedBody.isEmpty { updated.body = translated.translatedBody }
                    updated.factualChecks = AttachmentDiffAiEngine.verifyFactualPreservation(
                        sourceTexts: sourceTexts,
                        draftText: "\(updated.subject)\n\(updated.body)"
                    )
                    draft = updated
                } else {
                    draft = baseDraft
                }
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled else { return }
                errorMessage = error.localizedDescription
            }
        }
    }

    private func copyEmail() {
        guard let draft else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString("\(draft.subject)\n\n\(draft.body)", forType: .string)
        feedbackBannerText = l("diff_ai.signoff.copied_email")
    }

    private func copyBilingualNote() {
        guard let draft else { return }
        let note = """
        [\(draft.targetLanguage.nativeName)]
        \(draft.subject)

        \(draft.body)

        ---
        [\(nativeLanguage.nativeName)]
        \(draft.backTranslationSubject)

        \(draft.backTranslationBody)
        """
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(note, forType: .string)
        feedbackBannerText = l("diff_ai.signoff.copied_bilingual")
    }

    private func openInCompose() {
        guard let activeDraft = draft else { return }
        Task { @MainActor in
            let canReplyToNewer = activeDraft.intent != .internalEscalation && !newer.messageId.isEmpty
            if canReplyToNewer,
               let detail = try? await store.client.readMessage(id: newer.messageId, allowRemote: false) {
                store.prepareReply(detail: detail, replyAll: false)
                let existing = store.composeState.body
                store.composeState.subject = activeDraft.subject
                store.composeState.body = existing.hasPrefix("\n\n")
                    ? activeDraft.body + existing
                    : activeDraft.body + "\n\n" + existing
                store.composeState.suggestedTranslateLanguage = activeDraft.targetLanguage
            } else {
                store.prepareNewCompose()
                let acctId = store.composeState.accountId.isEmpty
                    ? (store.accounts.first?.id ?? "")
                    : store.composeState.accountId
                if activeDraft.intent != .internalEscalation {
                    store.composeState.to = newer.senderAddr
                }
                store.composeState.subject = activeDraft.subject
                store.composeState.body = ComposeSignatureHelper.applyInitialSignature(
                    body: activeDraft.body,
                    signature: store.signatureForAccount(id: acctId, context: .reply)
                )
                store.composeState.suggestedTranslateLanguage = activeDraft.targetLanguage
            }
            openWindow(id: "compose")
            dismiss()
            store.showActionToast(l("diff_ai.signoff.toast_compose_ready"))
        }
    }

    private func l(_ key: String) -> String { AttachmentDiffAiL10n.string(key, localeCode: localeCode) }
    private func lf(_ key: String, _ args: CVarArg...) -> String {
        String(format: AttachmentDiffAiL10n.string(key, localeCode: localeCode), locale: Locale(identifier: localeCode), arguments: args)
    }
}
