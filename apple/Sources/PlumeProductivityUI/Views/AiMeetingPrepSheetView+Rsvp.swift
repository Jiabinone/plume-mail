import AppKit
import PlumeAppCore
import PlumeModels
import PlumeProductivityKit
import SwiftUI

extension AiMeetingPrepSheetView {
    private var effectiveRsvpLanguage: TranslationTargetLanguage {
        useAutoRsvpLanguage ? detectedLanguage : manualRsvpLanguage
    }

    private var nativeLanguage: TranslationTargetLanguage {
        TranslationTargetLanguage.from(code: localeCode)
    }

    @ViewBuilder
    var rsvpStudioTabView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space4) {
                rsvpControlsCard

                if isGeneratingRsvp {
                    HStack(spacing: 10) {
                        ProgressView().controlSize(.small)
                        Text(l("meeting_prep.rsvp.generating"))
                            .plumeFont(PlumeTypography.callout)
                            .foregroundStyle(palette.inkSecondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, PlumeMetrics.space6)
                } else if let rsvpError {
                    VStack(spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 22))
                            .foregroundStyle(palette.accentDanger)
                        Text(rsvpError)
                            .plumeFont(PlumeTypography.callout)
                            .foregroundStyle(palette.inkPrimary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, PlumeMetrics.space4)
                } else if let draft = rsvpDraft {
                    rsvpDraftEditorCard(draft)
                    backTranslationCard(draft)
                    factualPreservationCard(draft)
                    rsvpFooterActions(draft)
                } else {
                    VStack(spacing: PlumeMetrics.space2) {
                        Image(systemName: "envelope.badge.shield.half.filled")
                            .font(.system(size: 26, weight: .light))
                            .foregroundStyle(palette.accentAi)
                        Text(l("meeting_prep.rsvp.empty_title"))
                            .plumeFont(PlumeTypography.cardTitle)
                            .foregroundStyle(palette.inkPrimary)
                        Text(l("meeting_prep.rsvp.empty_subtitle"))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: 440)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, PlumeMetrics.space6)
                }
            }
            .padding(PlumeMetrics.space4)
        }
    }

    // MARK: - Controls Card

    private var rsvpControlsCard: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            VStack(alignment: .leading, spacing: 6) {
                Text(l("meeting_prep.rsvp.intent_label"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkSecondary)
                HStack(spacing: 6) {
                    ForEach(AiMeetingRsvpIntent.allCases) { intent in
                        let selected = rsvpIntent == intent
                        Button {
                            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                                rsvpIntent = intent
                            }
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: intent.systemImage)
                                    .font(.system(size: 11, weight: .semibold))
                                Text(intent.localizedTitle(localeCode: localeCode))
                                    .plumeFont(PlumeTypography.caption)
                                    .fontWeight(selected ? .semibold : .medium)
                                    .lineLimit(1)
                            }
                            .foregroundStyle(selected ? palette.accentAi : palette.inkPrimary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(
                                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                    .fill(selected ? palette.accentAiSoft : palette.surfaceSubtle)
                            )
                            .overlay(
                                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                    .strokeBorder(selected ? palette.accentAi.opacity(0.45) : palette.borderSubtle, lineWidth: 1)
                            )
                        }
                        .buttonStyle(PlumePressButtonStyle())
                    }
                }
            }

            HStack(alignment: .top, spacing: PlumeMetrics.space3) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(l("meeting_prep.rsvp.tone_label"))
                        .plumeFont(PlumeTypography.sectionHeader)
                        .foregroundStyle(palette.inkSecondary)
                    Picker("", selection: $rsvpTone) {
                        ForEach(AiMeetingRsvpTone.allCases) { tone in
                            Text(tone.localizedTitle(localeCode: localeCode)).tag(tone)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                VStack(alignment: .leading, spacing: 6) {
                    Text(l("meeting_prep.rsvp.language_label"))
                        .plumeFont(PlumeTypography.sectionHeader)
                        .foregroundStyle(palette.inkSecondary)
                    HStack(spacing: 6) {
                        Toggle(
                            lf("meeting_prep.rsvp.language_auto", detectedLanguage.nativeName),
                            isOn: $useAutoRsvpLanguage
                        )
                        .toggleStyle(.checkbox)
                        .plumeFont(PlumeTypography.caption)

                        if !useAutoRsvpLanguage {
                            Picker("", selection: $manualRsvpLanguage) {
                                ForEach(TranslationTargetLanguage.allCases) { lang in
                                    Text(lang.nativeName).tag(lang)
                                }
                            }
                            .labelsHidden()
                            .frame(width: 112)
                        }
                    }
                }
                .frame(width: 240, alignment: .leading)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(l("meeting_prep.rsvp.note_label"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkSecondary)
                HStack(spacing: PlumeMetrics.space2) {
                    TextField(l("meeting_prep.rsvp.note_placeholder"), text: $rsvpNote)
                        .textFieldStyle(.roundedBorder)
                        .plumeFont(PlumeTypography.callout)

                    Button {
                        Task { await generateRsvpDraft() }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: rsvpDraft == nil ? "sparkles" : "arrow.clockwise")
                                .font(.system(size: 11, weight: .semibold))
                            Text(rsvpDraft == nil ? l("meeting_prep.rsvp.generate") : l("meeting_prep.rsvp.regenerate"))
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(.semibold)
                        }
                        .foregroundStyle(palette.inkOnAccent)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAi))
                    }
                    .buttonStyle(PlumePressButtonStyle())
                    .disabled(isGeneratingRsvp)
                }
            }
        }
        .padding(PlumeMetrics.space3 + 2)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Editable Draft, Back-Translation & Factual Checks

    private func rsvpDraftEditorCard(_ draft: AiMeetingRsvpDraft) -> some View {
        let subjectBinding = Binding<String>(
            get: { rsvpDraft?.subject ?? draft.subject },
            set: { newValue in
                if var current = rsvpDraft {
                    current.subject = newValue
                    rsvpDraft = current
                }
            }
        )
        let bodyBinding = Binding<String>(
            get: { rsvpDraft?.body ?? draft.body },
            set: { newValue in
                if var current = rsvpDraft {
                    current.body = newValue
                    rsvpDraft = current
                }
            }
        )

        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(l("meeting_prep.rsvp.subject_label"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkSecondary)
                Spacer()
                statusPill(draft.targetLanguage.nativeName, fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
            }

            TextField("", text: subjectBinding)
                .textFieldStyle(.roundedBorder)
                .plumeFont(PlumeTypography.callout)

            Text(l("meeting_prep.rsvp.body_label"))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkSecondary)
                .padding(.top, 2)

            TextEditor(text: bodyBinding)
                .font(.system(size: 13))
                .scrollContentBackground(.hidden)
                .padding(8)
                .frame(minHeight: 118, maxHeight: 160)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
        .padding(PlumeMetrics.space3 + 2)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func backTranslationCard(_ draft: AiMeetingRsvpDraft) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "checkmark.shield.fill")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(palette.accentSuccess)
                Text(lf("meeting_prep.rsvp.back_translation_title", draft.nativeLanguage.nativeName))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkSecondary)
            }

            Text(draft.backTranslation)
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkPrimary)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)

            if !draft.culturalNote.isEmpty {
                Divider().overlay(palette.borderSubtle)
                HStack(alignment: .top, spacing: 6) {
                    Text(l("meeting_prep.rsvp.cultural_note_label"))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.accentAi)
                    Text(draft.culturalNote)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .textSelection(.enabled)
                }
            }
        }
        .padding(PlumeMetrics.space3 + 2)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceSubtle))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func factualPreservationCard(_ draft: AiMeetingRsvpDraft) -> some View {
        let checks = AiMeetingPrepEngine.verifyFactualPreservation(source: input, draft: draft)
        return VStack(alignment: .leading, spacing: 6) {
            Text(l("meeting_prep.rsvp.factual_title"))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkSecondary)
            if checks.isEmpty {
                Text(l("meeting_prep.rsvp.factual_empty"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkTertiary)
            } else {
                PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                    ForEach(checks) { check in
                        HStack(spacing: 4) {
                            Image(systemName: check.preserved ? "checkmark.circle.fill" : "exclamationmark.circle")
                                .font(.system(size: 10, weight: .semibold))
                            Text("\(check.token) · \(check.preserved ? l("meeting_prep.rsvp.factual_preserved") : l("meeting_prep.rsvp.factual_missing"))")
                                .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                        }
                        .foregroundStyle(check.preserved ? palette.accentSuccess : palette.accentWarning)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(check.preserved ? palette.accentSuccessSoft : palette.accentWarningSoft))
                    }
                }
            }
        }
        .padding(PlumeMetrics.space3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func rsvpFooterActions(_ draft: AiMeetingRsvpDraft) -> some View {
        HStack(spacing: PlumeMetrics.space2) {
            Button {
                let text = "Subject: \(draft.subject)\n\n\(draft.body)"
                copyWithFeedback(text, toast: l("meeting_prep.rsvp.copied_draft"))
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "doc.on.doc")
                        .font(.system(size: 11, weight: .medium))
                    Text(l("meeting_prep.rsvp.copy_draft"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                }
                .foregroundStyle(palette.inkPrimary)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
            .buttonStyle(PlumePressButtonStyle())

            Spacer()

            Button {
                openDraftInCompose(draft)
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "square.and.pencil")
                        .font(.system(size: 11.5, weight: .semibold))
                    Text(l("meeting_prep.rsvp.open_compose"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                }
                .foregroundStyle(palette.inkOnAccent)
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentPrimary))
            }
            .buttonStyle(PlumePressButtonStyle())
        }
    }

    // MARK: - Actions

    private func generateRsvpDraft() async {
        rsvpError = nil
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
        let target = effectiveRsvpLanguage
        let native = nativeLanguage
        let glossaryEntries = TranslationGlossaryStore.shared.enabledEntries

        if isAiLive && !input.isSample {
            isGeneratingRsvp = true
            defer { isGeneratingRsvp = false }
            do {
                let prompt = AiMeetingPrepEngine.buildRsvpPrompt(
                    input: input,
                    intent: rsvpIntent,
                    tone: rsvpTone,
                    targetLanguage: target,
                    userNote: rsvpNote,
                    nativeLanguage: native,
                    glossaryEntries: glossaryEntries
                )
                let res = try await store.client.aiDraftReply(
                    messageId: input.sourceMessageId,
                    instruction: prompt,
                    outputLanguage: target.aiLanguageCode
                )
                rsvpDraft = AiMeetingPrepEngine.parseRsvpResponse(
                    rawText: res.body,
                    input: input,
                    intent: rsvpIntent,
                    tone: rsvpTone,
                    targetLanguage: target,
                    nativeLanguage: native,
                    localeCode: localeCode
                )
            } catch {
                if isDemoActive {
                    rsvpDraft = AiMeetingPrepEngine.demoRsvpDraft(
                        for: input,
                        intent: rsvpIntent,
                        tone: rsvpTone,
                        targetLanguage: target,
                        userNote: rsvpNote,
                        nativeLanguage: native,
                        localeCode: localeCode
                    )
                } else {
                    rsvpError = lf("meeting_prep.error.prefix", error.localizedDescription)
                }
            }
        } else {
            rsvpDraft = AiMeetingPrepEngine.demoRsvpDraft(
                for: input,
                intent: rsvpIntent,
                tone: rsvpTone,
                targetLanguage: target,
                userNote: rsvpNote,
                nativeLanguage: native,
                localeCode: localeCode
            )
        }
    }

    private func openDraftInCompose(_ draft: AiMeetingRsvpDraft) {
        if let detail = sourceDetail {
            store.prepareReply(detail: detail, replyAll: false)
            if let safeOrganizer = CalendarInviteHelper.singleSafeEmail(input.organizerEmail) {
                store.composeState.to = safeOrganizer
            }
            store.composeState.subject = draft.subject
            store.composeState.body = draft.body + "\n" + store.composeState.body
            store.composeState.suggestedTranslateLanguage = draft.targetLanguage
        } else {
            store.prepareNewCompose()
            if !input.accountId.isEmpty {
                store.composeState.accountId = input.accountId
            }
            if let safeOrganizer = CalendarInviteHelper.singleSafeEmail(input.organizerEmail) {
                store.composeState.to = safeOrganizer
            }
            store.composeState.subject = draft.subject
            store.composeState.body = draft.body + (store.composeState.body.isEmpty ? "" : "\n\n" + store.composeState.body)
            store.composeState.suggestedTranslateLanguage = draft.targetLanguage
        }
        dismiss()
        openWindow(id: "compose")
    }
}
