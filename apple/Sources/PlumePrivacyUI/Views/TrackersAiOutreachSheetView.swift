import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumePrivacyKit
import SwiftUI

/// 780×580 Atelier studio for composing cross-language carrier, airline, and billing
/// support/dispute emails with back-translation verification, deterministic identifier
/// fact-checking, and one-click Compose handoff.
package struct TrackersAiOutreachSheetView: View {
    @Bindable package var store: AppStore
    package let request: TrackersAiOutreachRequest
    package let onOpenInCompose: (_ subject: String, _ body: String, _ targetLanguage: TrackersAiLanguage) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var selectedIntent: TrackersAiSupportIntent
    @State private var selectedTone: TrackersAiTone = .polite
    @State private var targetLanguage: TrackersAiLanguage
    @State private var detectedLanguage: TrackersAiLanguage
    @State private var userNote: String = ""

    @State private var draftSubject: String = ""
    @State private var draftBody: String = ""
    @State private var backSubject: String = ""
    @State private var backBody: String = ""
    @State private var hasDraft: Bool = false
    @State private var glossaryAppliedCount: Int = 0

    @State private var isGenerating: Bool = false
    @State private var isBackTranslating: Bool = false
    @State private var errorMessage: String? = nil
    @State private var didCopyAll: Bool = false
    @State private var generationTask: Task<Void, Never>? = nil
    @State private var copyResetTask: Task<Void, Never>? = nil

    private var item: TrackerHubItem { request.item }
    private var localeCode: String { store.effectiveLocaleCode }
    private var isAiLive: Bool { store.settings.ai.enabled }
    private var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }
    private var canGenerate: Bool { isAiLive || isDemoActive }
    private var nativeLanguage: TrackersAiLanguage {
        TrackersAiLanguage.from(code: localeCode)
    }

    private var requiredIds: [String] {
        TrackersAiConciergeEngine.requiredIdentifiers(for: item)
    }

    private var missingIds: [String] {
        guard hasDraft else { return [] }
        return TrackersAiConciergeEngine.verifyIdentifierPreservation(
            item: item,
            subject: draftSubject,
            body: draftBody
        )
    }

    package init(
        store: AppStore,
        request: TrackersAiOutreachRequest,
        onOpenInCompose: @escaping (_ subject: String, _ body: String, _ targetLanguage: TrackersAiLanguage) -> Void
    ) {
        self.store = store
        self.request = request
        self.onOpenInCompose = onOpenInCompose
        let detected = TrackersAiConciergeEngine.detectMerchantLanguage(for: request.item)
        _selectedIntent = State(initialValue: request.initialIntent)
        _detectedLanguage = State(initialValue: detected)
        _targetLanguage = State(initialValue: detected)
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            hairlineDivider
            trackerContextStrip
            hairlineDivider
            controlsBar
            hairlineDivider
            workspaceContent
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            hairlineDivider
            footerBar
        }
        .frame(width: 780, height: 580)
        .background(palette.canvasDetail)
        .onExitCommand { dismiss() }
        .task(id: request.id) {
            TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
            if canGenerate && !hasDraft {
                triggerGenerate()
            }
        }
        .onDisappear {
            generationTask?.cancel()
            generationTask = nil
            copyResetTask?.cancel()
            copyResetTask = nil
        }
    }

    // MARK: - Header & Context Header

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "sparkles.rectangle.stack")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(l("trackers_ai.studio.title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)

                    badgePill(
                        lf("trackers_ai.studio.detected_lang", detectedLanguage.nativeName),
                        fg: palette.accentPrimary,
                        bg: palette.accentPrimarySoft
                    )
                }

                Text(l("trackers_ai.studio.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            Button { dismiss() } label: {
                Text(l("trackers_ai.studio.close"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.canvasDetail)
    }

    private var trackerContextStrip: some View {
        HStack(spacing: PlumeMetrics.space2 + 2) {
            badgePill(
                item.category.localizedTitle(localeCode: localeCode),
                fg: palette.accentOtp,
                bg: palette.accentOtpSoft
            )

            Text(item.senderName)
                .plumeFont(PlumeTypography.callout)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)

            Text(item.primaryCopyValue)
                .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                .foregroundStyle(palette.inkPrimary)
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.surfaceCard))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).strokeBorder(palette.borderSubtle, lineWidth: 1))
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)

            if let secondary = item.secondaryCopyField {
                Text("\(StructuredEntityL10n.string(secondary.labelKey, localeCode: localeCode)): \(secondary.value)")
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }

            Text("·")
                .foregroundStyle(palette.inkTertiary)

            Text(item.subject)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, 7)
        .background(palette.surfaceSubtle.opacity(palette.isDark ? 0.45 : 0.7))
    }

    // MARK: - Controls Bar

    private var controlsBar: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    Text(l("trackers_ai.studio.intent_label"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .padding(.trailing, 2)

                    ForEach(TrackersAiSupportIntent.allCases) { intent in
                        intentChip(intent)
                    }
                }
            }

            HStack(spacing: PlumeMetrics.space2 + 2) {
                HStack(spacing: 5) {
                    Text(l("trackers_ai.studio.tone_label"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                    Picker("", selection: $selectedTone) {
                        ForEach(TrackersAiTone.allCases) { tone in
                            Text(tone.localizedTitle(localeCode: localeCode)).tag(tone)
                        }
                    }
                    .labelsHidden()
                    .controlSize(.small)
                    .frame(width: 112)
                }

                HStack(spacing: 5) {
                    Text(l("trackers_ai.studio.target_lang"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                    Picker("", selection: $targetLanguage) {
                        ForEach(TrackersAiLanguage.allCases) { lang in
                            Text(lang.nativeName).tag(lang)
                        }
                    }
                    .labelsHidden()
                    .controlSize(.small)
                    .frame(width: 118)
                }

                Spacer(minLength: 0)
            }

            HStack(spacing: PlumeMetrics.space2) {
                TextField(l("trackers_ai.studio.note_placeholder"), text: $userNote)
                    .textFieldStyle(.plain)
                    .font(.system(size: 11.5))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))

                Button(action: triggerGenerate) {
                    HStack(spacing: 5) {
                        if isGenerating {
                            ProgressView().controlSize(.mini).scaleEffect(0.72).frame(width: 11, height: 11)
                        } else {
                            Image(systemName: "sparkles").font(.system(size: 11, weight: .semibold))
                        }
                        Text(l(hasDraft ? "trackers_ai.studio.regenerate" : "trackers_ai.studio.generate"))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.semibold)
                            .lineLimit(1)
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .disabled(isGenerating || !canGenerate)
                .fixedSize()
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.surfaceSubtle.opacity(palette.isDark ? 0.35 : 0.5))
    }

    private func intentChip(_ intent: TrackersAiSupportIntent) -> some View {
        let isActive = selectedIntent == intent
        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                selectedIntent = intent
            }
        } label: {
            HStack(spacing: 4.5) {
                Image(systemName: intent.systemImage)
                    .font(.system(size: 10, weight: .semibold))
                Text(intent.localizedTitle(localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(isActive ? .semibold : .medium)
                    .lineLimit(1)
            }
            .foregroundStyle(isActive ? palette.accentAi : palette.inkSecondary)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(Capsule().fill(isActive ? palette.accentAiSoft : palette.surfaceCard))
            .overlay(
                Capsule().strokeBorder(
                    isActive ? palette.accentAi.opacity(0.42) : palette.borderSubtle,
                    lineWidth: 1
                )
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .help(intent.localizedSubtitle(localeCode: localeCode))
    }

    // MARK: - Dual-Pane Workspace

    @ViewBuilder
    private var workspaceContent: some View {
        if !canGenerate {
            aiDisabledEmptyState
        } else if isGenerating && !hasDraft {
            VStack(spacing: PlumeMetrics.space2) {
                ProgressView().controlSize(.regular)
                Text(l("trackers_ai.studio.generating"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let errorMessage, !hasDraft {
            VStack(spacing: PlumeMetrics.space2) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(palette.accentDanger)
                Text(errorMessage)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.accentDanger)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, PlumeMetrics.space6)
                Button(l("trackers_ai.studio.error_retry"), action: triggerGenerate)
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if hasDraft {
            HStack(spacing: 0) {
                targetDraftPane
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                Rectangle().fill(palette.borderSubtle).frame(width: 1)
                backTranslationPane
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        } else {
            VStack(spacing: PlumeMetrics.space2) {
                Image(systemName: "sparkles")
                    .font(.system(size: 20, weight: .medium))
                    .foregroundStyle(palette.accentAi)
                Text(l("trackers_ai.studio.no_draft_hint"))
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkSecondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 380)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var aiDisabledEmptyState: some View {
        VStack(spacing: PlumeMetrics.space3) {
            ZStack {
                Circle().fill(palette.accentAiSoft).frame(width: 48, height: 48)
                Image(systemName: "sparkles")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            Text(l("trackers_ai.studio.ai_off_title"))
                .plumeFont(PlumeTypography.cardTitle)
                .foregroundStyle(palette.inkPrimary)
            Text(l("trackers_ai.studio.ai_off_body"))
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)
            Button(l("trackers_ai.drawer.open_settings")) {
                store.selectedSettingsTab = .ai
                dismiss()
                openSettings()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: false))
        }
        .padding(PlumeMetrics.space6)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var targetDraftPane: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: 6) {
                Text(l("trackers_ai.studio.draft_pane_title"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkSecondary)
                Spacer(minLength: 4)
                Text(targetLanguage.nativeName)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(palette.accentAiSoft))
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(l("trackers_ai.studio.subject_label"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                TextField("", text: $draftSubject)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(palette.inkPrimary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(l("trackers_ai.studio.body_label"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                TextEditor(text: $draftBody)
                    .font(.system(size: 12))
                    .foregroundStyle(palette.inkPrimary)
                    .scrollContentBackground(.hidden)
                    .padding(6)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
        }
        .padding(PlumeMetrics.space3)
    }

    private var backTranslationPane: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: 6) {
                Text(l("trackers_ai.studio.back_pane_title"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkSecondary)
                Spacer(minLength: 4)
                Text(nativeLanguage.nativeName)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(palette.accentPrimarySoft))
            }

            if isBackTranslating {
                HStack(spacing: 6) {
                    ProgressView().controlSize(.mini)
                    Text(l("trackers_ai.studio.back_translating"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            } else if targetLanguage == nativeLanguage && backBody.isEmpty {
                Text(l("trackers_ai.studio.back_same_lang"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            } else if backBody.isEmpty && backSubject.isEmpty {
                Text(l("trackers_ai.studio.back_empty"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                        if !backSubject.isEmpty {
                            Text(backSubject)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(palette.inkPrimary)
                                .textSelection(.enabled)
                        }
                        Text(backBody)
                            .font(.system(size: 12))
                            .foregroundStyle(palette.inkSecondary)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                }
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
        }
        .padding(PlumeMetrics.space3)
    }

    // MARK: - Footer

    private var footerBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            if hasDraft {
                identifierPreservationPill
            }

            if glossaryAppliedCount > 0 {
                badgePill(
                    lf("trackers_ai.studio.glossary_badge", Int64(glossaryAppliedCount)),
                    fg: palette.inkSecondary,
                    bg: palette.surfaceSubtle
                )
            }

            Spacer(minLength: PlumeMetrics.space2)

            Button { copySubjectAndBody() } label: {
                Label(
                    l(didCopyAll ? "trackers_ai.studio.copied_all" : "trackers_ai.studio.copy_all"),
                    systemImage: didCopyAll ? "checkmark" : "doc.on.doc"
                )
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.medium)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(!hasDraft)

            Button {
                onOpenInCompose(draftSubject, draftBody, targetLanguage)
            } label: {
                Label(l("trackers_ai.studio.open_compose"), systemImage: "paperplane.fill")
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .disabled(!hasDraft || draftBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.surfaceCard)
    }

    private var identifierPreservationPill: some View {
        let missing = missingIds
        let ok = missing.isEmpty
        let fg = ok ? palette.accentSuccess : palette.accentDanger
        let bg = ok ? palette.accentSuccessSoft : palette.accentDangerSoft
        let label = ok
            ? lf("trackers_ai.studio.id_check_ok", Int64(requiredIds.count))
            : lf("trackers_ai.studio.id_check_missing", missing.joined(separator: ", "))

        return HStack(spacing: 4) {
            Image(systemName: ok ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                .font(.system(size: 10, weight: .semibold))
            Text(label)
                .plumeFont(PlumeTypography.badgeCount)
                .lineLimit(1)
        }
        .foregroundStyle(fg)
        .padding(.horizontal, 8)
        .padding(.vertical, 3.5)
        .background(Capsule().fill(bg))
        .overlay(Capsule().strokeBorder(fg.opacity(0.28), lineWidth: 1))
        .fixedSize()
    }

    private var hairlineDivider: some View {
        Rectangle().fill(palette.borderSubtle).frame(height: 1)
    }

    private func badgePill(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(fg)
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Capsule().fill(bg))
    }

    // MARK: - Actions & AI Pipeline

    private func triggerGenerate() {
        generationTask?.cancel()
        errorMessage = nil

        let intent = selectedIntent
        let tone = selectedTone
        let chosenLang = targetLanguage
        let note = userNote
        let glossaryEntries = TranslationGlossaryStore.shared.enabledEntries
        let glossaryCount = glossaryEntries.count
        let currentItem = item
        let nativeLang = nativeLanguage

        if !isAiLive && isDemoActive {
            let demo = TrackersAiConciergeEngine.demoOutreachDraft(
                item: currentItem,
                intent: intent,
                tone: tone,
                targetLanguage: chosenLang,
                userNote: note,
                nativeLanguage: nativeLang,
                glossaryAppliedCount: glossaryCount
            )
            applyDraft(demo)
            return
        }

        guard isAiLive else { return }

        let prompt = TrackersAiConciergeEngine.buildOutreachPrompt(
            item: currentItem,
            intent: intent,
            tone: tone,
            targetLanguage: chosenLang,
            userNote: note,
            glossaryEntries: glossaryEntries
        )

        isGenerating = true
        generationTask = Task { @MainActor in
            defer { isGenerating = false }
            do {
                let parsed: TrackersAiOutreachDraft
                if let anchorId = resolveAnchorMessageId() {
                    let res = try await store.client.aiDraftReply(
                        messageId: anchorId,
                        instruction: prompt,
                        outputLanguage: chosenLang.aiLanguageCode
                    )
                    guard !Task.isCancelled else { return }
                    parsed = TrackersAiConciergeEngine.parseOutreachResponse(
                        rawBody: res.body,
                        rawSubject: res.subject,
                        item: currentItem,
                        intent: intent,
                        tone: tone,
                        targetLanguage: chosenLang,
                        glossaryAppliedCount: glossaryCount
                    )
                } else {
                    let seed = TrackersAiConciergeEngine.demoOutreachDraft(
                        item: currentItem,
                        intent: intent,
                        tone: tone,
                        targetLanguage: .en,
                        userNote: note,
                        nativeLanguage: nativeLang,
                        glossaryAppliedCount: glossaryCount
                    )
                    if chosenLang == .en {
                        parsed = seed
                    } else {
                        let tr = try await store.client.aiTranslateText(
                            subject: seed.subject,
                            body: seed.body,
                            targetLanguage: chosenLang.aiLanguageCode
                        )
                        guard !Task.isCancelled else { return }
                        parsed = TrackersAiConciergeEngine.parseOutreachResponse(
                            rawBody: tr.translatedBody,
                            rawSubject: tr.translatedSubject,
                            item: currentItem,
                            intent: intent,
                            tone: tone,
                            targetLanguage: chosenLang,
                            glossaryAppliedCount: glossaryCount
                        )
                    }
                }

                applyDraft(parsed)

                if chosenLang == nativeLang {
                    backSubject = parsed.subject
                    backBody = parsed.body
                } else {
                    isBackTranslating = true
                    defer { isBackTranslating = false }
                    if let back = try? await store.client.aiTranslateText(
                        subject: parsed.subject,
                        body: parsed.body,
                        targetLanguage: nativeLang.aiLanguageCode
                    ), !Task.isCancelled {
                        backSubject = back.translatedSubject
                        backBody = back.translatedBody
                    }
                }
            } catch {
                guard !Task.isCancelled else { return }
                if isDemoActive {
                    let demo = TrackersAiConciergeEngine.demoOutreachDraft(
                        item: currentItem,
                        intent: intent,
                        tone: tone,
                        targetLanguage: chosenLang,
                        userNote: note,
                        nativeLanguage: nativeLang,
                        glossaryAppliedCount: glossaryCount
                    )
                    applyDraft(demo)
                } else {
                    errorMessage = error.localizedDescription
                }
            }
        }
    }

    private func applyDraft(_ draft: TrackersAiOutreachDraft) {
        draftSubject = draft.subject
        draftBody = draft.body
        backSubject = draft.backTranslationSubject
        backBody = draft.backTranslationBody
        glossaryAppliedCount = draft.glossaryAppliedCount
        hasDraft = true
    }

    private func resolveAnchorMessageId() -> String? {
        if store.messages.contains(where: { $0.id == item.messageId }) {
            return item.messageId
        }
        return store.selectedMessageId ?? store.messages.first?.id
    }

    private func copySubjectAndBody() {
        let combined = "\(draftSubject)\n\n\(draftBody)"
        store.copyWithToast(value: combined, label: l("trackers_ai.studio.toast_copied"))
        copyResetTask?.cancel()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { didCopyAll = true }
        copyResetTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.8))
            guard !Task.isCancelled else { return }
            PlumeMotion.perform(PlumeMotion.hover, reduceMotion: reduceMotion) { didCopyAll = false }
        }
    }

    private func l(_ key: String) -> String {
        TrackersAiConciergeL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        String(format: l(key), locale: store.effectiveLocale, arguments: args)
    }
}
