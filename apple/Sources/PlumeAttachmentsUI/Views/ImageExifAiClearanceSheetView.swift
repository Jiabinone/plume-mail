import AppKit
import PlumeAppCore
import PlumeAttachmentsKit
import PlumeClient
import PlumeModels
import SwiftUI

/// Dedicated `680×520` Atelier studio sheet for generating cross-language Safe-Share image
/// clearance cover notes and compliance memos with live back-translation verification,
/// Fact Guard (verifying filename, dimensions, GPS-removed status, and scrubbed tag count),
/// Markdown report copy, and 1-click Scrub & Open Clean Draft in Compose.
package struct ImageExifAiClearanceSheetView: View {
    @Bindable package var store: AppStore
    package let item: IndexedAttachmentItem
    package let report: ImageMetadataInspectionReport
    package let audit: ImageExifAiAuditReport?
    package let bilingualTags: ImageExifBilingualTagResult?
    package let scrubResult: ImageMetadataScrubResult?
    package let onEnsureScrubbed: () -> ImageMetadataScrubResult?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.plumePalette) private var palette
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings

    @State private var audience: ImageExifClearanceAudience
    @State private var targetLanguage: TranslationTargetLanguage
    @State private var userInstruction = ""
    @State private var draft: ImageExifClearanceDraft?
    @State private var isGenerating = false
    @State private var errorMessage: String?
    @State private var feedbackText: String?
    @State private var generationTask: Task<Void, Never>?

    private var localeCode: String { store.effectiveLocaleCode }
    private var nativeLanguage: TranslationTargetLanguage { TranslationTargetLanguage.from(code: localeCode) }
    private var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode || report.isDemoSample }
    private var isAiLive: Bool { store.settings.ai.enabled }

    @MainActor
    package init(
        store: AppStore,
        item: IndexedAttachmentItem,
        report: ImageMetadataInspectionReport,
        audit: ImageExifAiAuditReport?,
        bilingualTags: ImageExifBilingualTagResult?,
        scrubResult: ImageMetadataScrubResult?,
        initialLanguage: TranslationTargetLanguage,
        onEnsureScrubbed: @escaping () -> ImageMetadataScrubResult?
    ) {
        self.store = store
        self.item = item
        self.report = report
        self.audit = audit
        self.bilingualTags = bilingualTags
        self.scrubResult = scrubResult
        self.onEnsureScrubbed = onEnsureScrubbed

        let defaultAudience: ImageExifClearanceAudience = (audit?.verdict == .clearToShare)
            ? .externalClient
            : .legalCompliance
        self._audience = State(initialValue: defaultAudience)
        self._targetLanguage = State(initialValue: initialLanguage)
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)
            HStack(spacing: 0) {
                leftConfigColumn.frame(width: 228)
                Rectangle().fill(palette.borderSubtle).frame(width: 1)
                rightWorkspaceColumn
            }
            Divider().overlay(palette.borderSubtle)
            footerBar
        }
        .frame(width: 680, height: 520)
        .background(palette.canvasDetail)
        .onAppear {
            if draft == nil { generateDraft() }
        }
        .onChange(of: audience) { _, newAudience in
            guard var current = draft else { return }
            let guardResult = ImageExifAiAuditorEngine.evaluateFactGuard(
                subject: current.subject,
                body: current.body,
                report: report,
                scrubResult: scrubResult,
                audience: newAudience
            )
            current.factGuard = guardResult
            current.factGuardWarnings = guardResult.warningStrings
            draft = current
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
                Text(l("image_exif_ai.clearance.title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                Text("\(scrubResult?.suggestedFilename ?? report.filename) · \(l("image_exif_ai.clearance.subtitle"))")
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            PlumeIconButton(
                systemImage: "xmark",
                size: 24,
                iconSize: 10.5,
                helpText: l("image_exif_ai.clearance.close"),
                accessibilityLabelText: l("image_exif_ai.clearance.close")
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
                    audienceSection
                    Divider().overlay(palette.borderSubtle)
                    languageSection
                    Divider().overlay(palette.borderSubtle)
                    instructionSection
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
                    Text(draft == nil ? l("image_exif_ai.clearance.generate") : l("image_exif_ai.clearance.regenerate"))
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

    private var audienceSection: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(l("image_exif_ai.clearance.audience_heading"))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkTertiary)
                .textCase(.uppercase)

            ForEach(ImageExifClearanceAudience.allCases) { option in
                let isSelected = audience == option
                let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                Button { audience = option } label: {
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
                                .font(.system(size: 9.5))
                                .foregroundStyle(palette.inkSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(6.5)
                    .background(shape.fill(isSelected ? palette.accentAiSoft : palette.surfaceCard))
                    .overlay(shape.strokeBorder(isSelected ? palette.accentAi.opacity(0.45) : palette.borderSubtle, lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var languageSection: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(l("image_exif_ai.clearance.language_heading"))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkTertiary)
                .textCase(.uppercase)
            Picker("", selection: $targetLanguage) {
                ForEach(TranslationTargetLanguage.allCases) { lang in
                    Text(lang.nativeName).tag(lang)
                }
            }
            .labelsHidden()
            .controlSize(.small)
            .frame(maxWidth: .infinity)
        }
    }

    private var instructionSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(l("image_exif_ai.clearance.instruction_heading"))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkTertiary)
                .textCase(.uppercase)
            TextField(l("image_exif_ai.clearance.instruction_placeholder"), text: $userInstruction, axis: .vertical)
                .textFieldStyle(.plain)
                .font(.system(size: 11))
                .lineLimit(2...4)
                .padding(6.5)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
    }

    // MARK: - Right Workspace Column

    @ViewBuilder
    private var rightWorkspaceColumn: some View {
        if isGenerating {
            VStack(spacing: PlumeMetrics.space3) {
                ProgressView().controlSize(.regular)
                Text(l("image_exif_ai.clearance.generating"))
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
                    .frame(maxWidth: 320)
                Button(l("image_exif_ai.audit.retry"), action: generateDraft)
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if draft != nil {
            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                    if !isDemoActive && !isAiLive {
                        aiDisabledInlineNotice
                    }
                    factGuardStrip
                    targetDraftPane
                    backTranslationPane
                }
                .padding(PlumeMetrics.space3)
            }
        }
    }

    private var aiDisabledInlineNotice: some View {
        HStack(spacing: 8) {
            Image(systemName: "cpu").font(.system(size: 11.5)).foregroundStyle(palette.accentWarning)
            Text(l("image_exif_ai.ai_disabled.banner")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkPrimary)
            Spacer()
            Button(l("image_exif_ai.ai_disabled.open_settings")) {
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

    private var factGuardStrip: some View {
        let guardResult = draft?.factGuard ?? ImageExifClearanceFactGuard()
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: guardResult.isClean ? "checkmark.shield.fill" : "exclamationmark.shield.fill")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(guardResult.isClean ? palette.accentSuccess : palette.accentDanger)
                Text(l("image_exif_ai.clearance.guard_heading"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                Spacer()
                Text(l(guardResult.isClean ? "image_exif_ai.clearance.guard_clean" : "image_exif_ai.clearance.guard_attention"))
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(guardResult.isClean ? palette.accentSuccess : palette.accentDanger)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(guardResult.isClean ? palette.accentSuccessSoft : palette.accentDangerSoft))
            }

            AttachmentFlowLayout(horizontalSpacing: 5, verticalSpacing: 5) {
                ForEach(guardResult.preservedFacts, id: \.self) { fact in
                    guardPill(icon: "checkmark.circle.fill", text: lf("image_exif_ai.clearance.guard_preserved", fact), fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
                }
                ForEach(guardResult.missingFacts, id: \.self) { missing in
                    guardPill(icon: "exclamationmark.circle.fill", text: lf("image_exif_ai.clearance.guard_missing", missing), fg: palette.accentWarning, bg: palette.accentWarningSoft)
                }
                if audience.isExternalFacing {
                    if guardResult.leakedSensitiveTokens.isEmpty {
                        guardPill(icon: "lock.shield.fill", text: l("image_exif_ai.clearance.guard_external_safe"), fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
                    } else {
                        ForEach(guardResult.leakedSensitiveTokens, id: \.self) { leaked in
                            guardPill(icon: "xmark.octagon.fill", text: lf("image_exif_ai.clearance.guard_leaked", leaked), fg: palette.accentDanger, bg: palette.accentDangerSoft)
                        }
                    }
                }
            }
        }
        .padding(PlumeMetrics.space3)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func guardPill(icon: String, text: String, fg: Color, bg: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon).font(.system(size: 9.5))
            Text(text).font(.system(size: 10, weight: .semibold)).lineLimit(1)
        }
        .foregroundStyle(fg)
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(Capsule().fill(bg))
    }

    private var targetDraftPane: some View {
        let recipientBinding = Binding<String>(
            get: { draft?.recipientSuggestion ?? "" },
            set: { draft?.recipientSuggestion = $0 }
        )
        let subjectBinding = Binding<String>(
            get: { draft?.subject ?? "" },
            set: { newVal in
                guard var current = draft else { return }
                current.subject = newVal
                let guardResult = ImageExifAiAuditorEngine.evaluateFactGuard(
                    subject: newVal,
                    body: current.body,
                    report: report,
                    scrubResult: scrubResult,
                    audience: current.audience
                )
                current.factGuard = guardResult
                current.factGuardWarnings = guardResult.warningStrings
                draft = current
            }
        )
        let bodyBinding = Binding<String>(
            get: { draft?.body ?? "" },
            set: { newVal in
                guard var current = draft else { return }
                current.body = newVal
                let guardResult = ImageExifAiAuditorEngine.evaluateFactGuard(
                    subject: current.subject,
                    body: newVal,
                    report: report,
                    scrubResult: scrubResult,
                    audience: current.audience
                )
                current.factGuard = guardResult
                current.factGuardWarnings = guardResult.warningStrings
                draft = current
            }
        )

        return VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text(lf("image_exif_ai.clearance.draft_heading", targetLanguage.nativeName))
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
                Text(l("image_exif_ai.clearance.recipient_label")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                TextField(l("image_exif_ai.clearance.recipient_placeholder"), text: recipientBinding)
                    .textFieldStyle(.plain)
                    .font(.system(size: 11.5, design: .monospaced))
                    .padding(.horizontal, 8).padding(.vertical, 5)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.canvasDetail))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(l("image_exif_ai.clearance.subject_label")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                TextField("", text: subjectBinding)
                    .textFieldStyle(.plain)
                    .plumeFont(PlumeTypography.caption).fontWeight(.medium)
                    .padding(.horizontal, 8).padding(.vertical, 5)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.canvasDetail))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(l("image_exif_ai.clearance.body_label")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                TextEditor(text: bodyBinding)
                    .font(.system(size: 11.5))
                    .scrollContentBackground(.hidden)
                    .padding(6)
                    .frame(minHeight: 112)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.canvasDetail))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
        }
        .padding(PlumeMetrics.space3)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private var backTranslationPane: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "character.book.closed")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
                Text(lf("image_exif_ai.clearance.back_heading", nativeLanguage.nativeName))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                Spacer()
                Text(l("image_exif_ai.clearance.back_hint"))
                    .font(.system(size: 10))
                    .foregroundStyle(palette.inkTertiary)
            }

            Divider().overlay(palette.borderSubtle)

            if let draft {
                Text(draft.backTranslationSubject)
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                    .textSelection(.enabled)
                Text(draft.backTranslationBody)
                    .plumeFont(PlumeTypography.timestamp)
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

    // MARK: - Footer

    private var footerBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Button(action: copyMarkdownReport) {
                Label(l("image_exif_ai.clearance.copy_markdown"), systemImage: "doc.plaintext")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))

            Button(action: copyNotice) {
                Label(l("image_exif_ai.clearance.copy_notice"), systemImage: "doc.on.doc")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(draft == nil)

            Spacer()

            Button(l("image_exif_ai.clearance.close")) { dismiss() }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))

            Button(action: scrubAndOpenInCompose) {
                Label(l("image_exif_ai.clearance.open_compose"), systemImage: "square.and.pencil")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .disabled(draft == nil)
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasList)
    }

    // MARK: - Generation & Handoff

    private func suggestedRecipient(for audience: ImageExifClearanceAudience) -> String {
        switch audience {
        case .internalTeam, .legalCompliance, .externalClient, .pressMedia:
            return ""
        }
    }

    private func generateDraft() {
        generationTask?.cancel()
        errorMessage = nil
        feedbackText = nil

        let curAudience = audience
        let targetLang = targetLanguage
        let nativeLang = nativeLanguage
        let recipient = suggestedRecipient(for: curAudience)

        if isDemoActive || !isAiLive {
            draft = ImageExifAiAuditorEngine.demoClearanceDraft(
                report: report,
                audit: audit,
                scrubResult: scrubResult,
                audience: curAudience,
                targetLanguage: targetLang,
                nativeLanguage: nativeLang,
                recipientSuggestion: recipient,
                usedFallback: !isDemoActive
            )
            return
        }

        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: false, localeCode: localeCode)
        let glossaryEntries = TranslationGlossaryStore.shared.enabledEntries
        let prompt = ImageExifAiAuditorEngine.buildClearancePrompt(
            report: report,
            audit: audit,
            scrubResult: scrubResult,
            audience: curAudience,
            targetLanguage: targetLang,
            nativeLanguage: nativeLang,
            userInstruction: userInstruction,
            glossaryEntries: glossaryEntries
        )
        let anchorId = !item.messageId.isEmpty ? item.messageId : (store.messages.first?.id ?? "")
        let fallbackSubj = scrubResult?.suggestedFilename ?? report.filename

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
                    if var parsed = ImageExifAiAuditorEngine.parseClearanceDraft(
                        raw: res.body,
                        fallbackSubject: res.subject.isEmpty ? fallbackSubj : res.subject,
                        report: report,
                        scrubResult: scrubResult,
                        audience: curAudience,
                        targetLanguage: targetLang,
                        recipientSuggestion: recipient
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

                var fallback = ImageExifAiAuditorEngine.demoClearanceDraft(
                    report: report,
                    audit: audit,
                    scrubResult: scrubResult,
                    audience: curAudience,
                    targetLanguage: targetLang,
                    nativeLanguage: nativeLang,
                    recipientSuggestion: recipient,
                    usedFallback: true
                )
                if let tr = try? await store.client.aiTranslateText(
                    subject: fallback.subject,
                    body: fallback.body,
                    targetLanguage: targetLang.aiLanguageCode,
                    glossary: TranslationGlossaryStore.shared.rpcGlossaryParams
                ) {
                    if !tr.translatedSubject.isEmpty { fallback.subject = tr.translatedSubject }
                    if !tr.translatedBody.isEmpty { fallback.body = tr.translatedBody }
                    let guardResult = ImageExifAiAuditorEngine.evaluateFactGuard(
                        subject: fallback.subject,
                        body: fallback.body,
                        report: report,
                        scrubResult: scrubResult,
                        audience: curAudience
                    )
                    fallback.factGuard = guardResult
                    fallback.factGuardWarnings = guardResult.warningStrings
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

    private func copyNotice() {
        guard let draft else { return }
        let payload = """
        Subject: \(draft.subject)

        \(draft.body)

        ---
        \(lf("image_exif_ai.clearance.back_heading", nativeLanguage.nativeName)):
        \(draft.backTranslationSubject)

        \(draft.backTranslationBody)
        """
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(payload, forType: .string)
        feedbackText = l("image_exif_ai.clearance.copied_notice")
    }

    private func copyMarkdownReport() {
        let md = ImageExifAiAuditorEngine.renderClearanceMarkdown(
            report: report,
            audit: audit,
            bilingualTags: bilingualTags,
            scrubResult: scrubResult,
            clearanceDraft: draft,
            localeCode: localeCode
        )
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(md, forType: .string)
        feedbackText = l("image_exif_ai.clearance.copied_markdown")
    }

    private func scrubAndOpenInCompose() {
        guard let activeDraft = draft else { return }
        let cleanCopy = scrubResult ?? onEnsureScrubbed()
        store.prepareNewCompose()
        let acctId = store.composeState.accountId.isEmpty
            ? (store.accounts.first?.id ?? "")
            : store.composeState.accountId
        store.composeState.to = activeDraft.recipientSuggestion.trimmingCharacters(in: .whitespacesAndNewlines)
        store.composeState.subject = activeDraft.subject
        store.composeState.body = ComposeSignatureHelper.applyInitialSignature(
            body: activeDraft.body,
            signature: store.signatureForAccount(id: acctId, context: .newMessage)
        )
        store.composeState.suggestedTranslateLanguage = activeDraft.targetLanguage
        store.lastComposeError = nil
        if let cleanCopy {
            Task { @MainActor in
                await store.addComposeAttachmentData(
                    filename: cleanCopy.suggestedFilename,
                    contentType: cleanCopy.contentType,
                    data: cleanCopy.data
                )
            }
        }
        openWindow(id: "compose")
        dismiss()
        store.showActionToast(l("image_exif_ai.clearance.toast_compose"))
    }

    private func l(_ key: String) -> String { ImageExifAiAuditorL10n.string(key, localeCode: localeCode) }
    private func lf(_ key: String, _ args: CVarArg...) -> String {
        String(format: ImageExifAiAuditorL10n.string(key, localeCode: localeCode), locale: Locale(identifier: localeCode), arguments: args)
    }
}
