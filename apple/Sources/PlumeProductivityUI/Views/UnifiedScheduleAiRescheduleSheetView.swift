import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeProductivityKit
import SwiftUI

/// Dedicated 760×580 modal studio for drafting cross-language reschedule, async-conversion,
/// delay-update, and agenda-ping emails with timezone-paired slots, back-translation, and Fact Guard.
struct UnifiedScheduleAiRescheduleSheetView: View {
    @Bindable var store: AppStore
    let event: UnifiedScheduleEvent
    let allEvents: [UnifiedScheduleEvent]

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var intent: UnifiedScheduleRescheduleIntent
    @State private var tone: UnifiedScheduleRescheduleTone = .diplomatic
    @State private var targetLanguageOverride: TranslationTargetLanguage? = nil
    @State private var recipientTimeZone: UnifiedScheduleCounterpartyTimeZone = .local
    @State private var proposedSlots: [UnifiedScheduleProposedSlot] = []
    @State private var userNote: String = ""
    @State private var draft: UnifiedScheduleRescheduleDraft? = nil
    @State private var isGenerating: Bool = false
    @State private var isBackTranslating: Bool = false
    @State private var isBackTranslationExpanded: Bool = true
    @State private var errorMessage: String? = nil
    @State private var didCopyDraft: Bool = false
    @State private var generationTask: Task<Void, Never>? = nil
    @State private var backTranslateTask: Task<Void, Never>? = nil
    @State private var copyResetTask: Task<Void, Never>? = nil

    init(store: AppStore, event: UnifiedScheduleEvent, allEvents: [UnifiedScheduleEvent]) {
        self.store = store
        self.event = event
        self.allEvents = allEvents
        let defaultIntent: UnifiedScheduleRescheduleIntent = event.isOverdue
            ? .gracefulDelayUpdate
            : (event.isConflict || event.kind == .meeting ? .proposeNewSlot : .preMeetingAgendaPing)
        _intent = State(initialValue: defaultIntent)
    }

    private var localeCode: String { store.effectiveLocaleCode }
    private var isAiLive: Bool { store.settings.ai.enabled }
    private var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo") }
    private var detectedLanguage: TranslationTargetLanguage { UnifiedScheduleAiEngine.detectPreferredLanguage(for: event, fallbackLocale: localeCode) }
    private var effectiveTargetLanguage: TranslationTargetLanguage { targetLanguageOverride ?? detectedLanguage }
    private var nativeLanguage: TranslationTargetLanguage { localeCode.lowercased().hasPrefix("en") ? .en : TranslationTargetLanguage.from(code: localeCode) }
    private var recipientEmail: String { UnifiedScheduleAiEngine.extractRecipientEmail(from: event) }

    private func s(_ key: String) -> String { UnifiedScheduleAiL10n.string(key, localeCode: localeCode) }
    private func sf(_ key: String, _ args: CVarArg...) -> String {
        String(format: UnifiedScheduleAiL10n.string(key, localeCode: localeCode), locale: Locale(identifier: localeCode), arguments: args)
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)
            eventContextStrip
            Divider().overlay(palette.borderSubtle)
            HStack(spacing: 0) {
                leftControlsColumn.frame(width: 274)
                Divider().overlay(palette.borderSubtle)
                rightDraftColumn.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            Divider().overlay(palette.borderSubtle)
            footerBar
        }
        .frame(width: 760, height: 580)
        .background(palette.canvasDetail)
        .onAppear {
            refreshProposedSlots(preservingSelection: false)
            if draft == nil { triggerGenerate() }
        }
        .onChange(of: recipientTimeZone) { _, _ in
            refreshProposedSlots(preservingSelection: true)
            if !isAiLive { triggerGenerate() }
        }
        .onDisappear {
            generationTask?.cancel(); generationTask = nil
            backTranslateTask?.cancel(); backTranslateTask = nil
            copyResetTask?.cancel(); copyResetTask = nil
        }
    }

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "calendar.badge.clock").font(.system(size: 13, weight: .semibold)).foregroundStyle(palette.accentAi)
            }.frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 1.5) {
                Text(s("sched_ai.studio.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary).lineLimit(1)
                Text(s("sched_ai.studio.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }
            Spacer(minLength: PlumeMetrics.space2)
            Button { dismiss() } label: {
                Text(s("sched_ai.studio.close")).plumeFont(PlumeTypography.caption).fontWeight(.medium)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.canvasDetail)
    }

    private var eventContextStrip: some View {
        let timeStr = UnifiedScheduleCardPresentation.formattedTime(for: event, includeDate: true, locale: store.effectiveLocale)
        return HStack(spacing: 8) {
            UnifiedSchedulePillBadge(text: event.kind.localizedTitle(localeCode: localeCode), icon: event.kind.systemImage,
                                     fg: event.kind.accentColor(in: palette), bg: event.kind.softAccentColor(in: palette))
            Text(event.title).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary).lineLimit(1)
            if event.isConflict {
                UnifiedSchedulePillBadge(text: UnifiedScheduleCalendarL10n.string("sched_hub.badge.conflict", localeCode: localeCode),
                                         icon: "exclamationmark.triangle.fill", fg: palette.accentWarning, bg: palette.accentWarningSoft)
            }
            if event.isOverdue {
                UnifiedSchedulePillBadge(text: UnifiedScheduleCalendarL10n.string("sched_hub.badge.overdue", localeCode: localeCode),
                                         icon: "exclamationmark.circle.fill", fg: palette.accentDanger, bg: palette.accentDangerSoft)
            }
            Spacer(minLength: 6)
            if !recipientEmail.isEmpty {
                Text(sf("sched_ai.studio.recipient_label", recipientEmail))
                    .font(.system(size: 10.5, weight: .medium)).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }
            Text(timeStr).plumeFont(PlumeTypography.timestamp).monospacedDigit().foregroundStyle(palette.inkSecondary)
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, 8)
        .background(palette.canvasList.opacity(0.65))
    }

    private var leftControlsColumn: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                VStack(alignment: .leading, spacing: 5) {
                    sectionLabel("sched_ai.studio.intent_section")
                    ForEach(UnifiedScheduleRescheduleIntent.allCases) { intentRow($0) }
                }

                VStack(alignment: .leading, spacing: 5) {
                    sectionLabel("sched_ai.studio.tone_section")
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 5), GridItem(.flexible(), spacing: 5)], spacing: 5) {
                        ForEach(UnifiedScheduleRescheduleTone.allCases) { toneChip($0) }
                    }
                }

                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 4) {
                        sectionLabel("sched_ai.studio.target_lang_section")
                        Picker("", selection: $targetLanguageOverride) {
                            Text(sf("sched_ai.studio.auto_detected", detectedLanguage.nativeName)).tag(Optional<TranslationTargetLanguage>.none)
                            ForEach(TranslationTargetLanguage.allCases) { Text($0.nativeName).tag(Optional($0)) }
                        }.labelsHidden().controlSize(.small)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        sectionLabel("sched_ai.studio.tz_section")
                        Picker("", selection: $recipientTimeZone) {
                            ForEach(UnifiedScheduleCounterpartyTimeZone.allCases) { Text($0.localizedTitle(localeCode: localeCode)).tag($0) }
                        }.labelsHidden().controlSize(.small)
                    }
                }

                if intent == .proposeNewSlot {
                    VStack(alignment: .leading, spacing: 4) {
                        sectionLabel("sched_ai.studio.slots_section")
                        Text(s("sched_ai.studio.slots_hint")).font(.system(size: 9.5)).foregroundStyle(palette.inkTertiary)
                        ForEach($proposedSlots) { slotChipRow(slot: $0) }
                    }
                }

                VStack(alignment: .leading, spacing: 4) {
                    sectionLabel("sched_ai.studio.note_section")
                    TextField(s("sched_ai.studio.note_placeholder"), text: $userNote)
                        .textFieldStyle(.plain).font(.system(size: 11)).padding(7)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.surfaceSubtle))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).strokeBorder(palette.borderSubtle, lineWidth: 0.75))
                }

                Button { triggerGenerate() } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "sparkles").font(.system(size: 11, weight: .semibold))
                        Text(s(draft == nil ? "sched_ai.studio.generate" : "sched_ai.studio.regenerate"))
                            .plumeFont(PlumeTypography.caption).fontWeight(.semibold)
                    }.frame(maxWidth: .infinity)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .disabled(isGenerating)
            }
            .padding(PlumeMetrics.space3)
        }
        .background(palette.surfaceCard.opacity(0.65))
    }

    private func intentRow(_ option: UnifiedScheduleRescheduleIntent) -> some View {
        let active = intent == option
        return Button { PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { intent = option } } label: {
            HStack(spacing: 6) {
                Image(systemName: option.systemImage).font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(active ? palette.accentPrimary : palette.inkSecondary)
                VStack(alignment: .leading, spacing: 1) {
                    Text(option.localizedTitle(localeCode: localeCode))
                        .font(.system(size: 11, weight: active ? .semibold : .medium)).foregroundStyle(palette.inkPrimary)
                    Text(option.localizedSubtitle(localeCode: localeCode))
                        .font(.system(size: 9.5)).foregroundStyle(palette.inkTertiary).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 7).padding(.vertical, 5)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(active ? palette.accentPrimarySoft : palette.surfaceSubtle.opacity(0.65)))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).strokeBorder(active ? palette.accentPrimary.opacity(0.45) : palette.borderSubtle, lineWidth: 0.75))
        }.buttonStyle(.plain).focusEffectDisabled()
    }

    private func toneChip(_ option: UnifiedScheduleRescheduleTone) -> some View {
        let active = tone == option
        return Button { PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { tone = option } } label: {
            HStack(spacing: 4) {
                Image(systemName: option.systemImage).font(.system(size: 10, weight: .medium))
                Text(option.localizedTitle(localeCode: localeCode)).font(.system(size: 10.5, weight: active ? .semibold : .medium)).lineLimit(1)
            }
            .foregroundStyle(active ? palette.accentPrimary : palette.inkSecondary)
            .frame(maxWidth: .infinity).padding(.vertical, 5)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(active ? palette.accentPrimarySoft : palette.surfaceSubtle.opacity(0.65)))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).strokeBorder(active ? palette.accentPrimary.opacity(0.45) : palette.borderSubtle, lineWidth: 0.75))
        }.buttonStyle(.plain).focusEffectDisabled()
    }

    private func slotChipRow(slot: Binding<UnifiedScheduleProposedSlot>) -> some View {
        let selected = slot.wrappedValue.isSelected
        return Button { PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { slot.wrappedValue.isSelected.toggle() } } label: {
            HStack(spacing: 6) {
                Image(systemName: selected ? "checkmark.circle.fill" : "circle").font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(selected ? palette.accentPrimary : palette.inkTertiary)
                VStack(alignment: .leading, spacing: 1) {
                    Text(recipientTimeZone == .local ? slot.wrappedValue.localLabel : "\(slot.wrappedValue.counterpartyLabel) [\(recipientTimeZone.shortTag)]")
                        .font(.system(size: 10.5, weight: .medium)).foregroundStyle(palette.inkPrimary).lineLimit(1)
                    if recipientTimeZone != .local {
                        Text(slot.wrappedValue.localLabel).font(.system(size: 9.5)).foregroundStyle(palette.inkTertiary).lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 7).padding(.vertical, 4.5)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(selected ? palette.accentPrimarySoft : palette.surfaceSubtle.opacity(0.6)))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).strokeBorder(selected ? palette.accentPrimary.opacity(0.4) : palette.borderSubtle, lineWidth: 0.75))
        }.buttonStyle(.plain).focusEffectDisabled()
    }

    @ViewBuilder
    private var rightDraftColumn: some View {
        if isGenerating {
            VStack(spacing: PlumeMetrics.space2) {
                ProgressView().controlSize(.regular)
                Text(s("sched_ai.studio.generating")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let errorMessage {
            VStack(spacing: PlumeMetrics.space2) {
                Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 20, weight: .semibold)).foregroundStyle(palette.accentDanger)
                Text(errorMessage).plumeFont(PlumeTypography.caption).foregroundStyle(palette.accentDanger)
                    .multilineTextAlignment(.center).padding(.horizontal, PlumeMetrics.space4)
                Button(s("sched_ai.studio.retry")) { triggerGenerate() }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let activeDraft = draft {
            draftEditorView(activeDraft)
        } else {
            VStack(spacing: PlumeMetrics.space2) {
                Image(systemName: "text.badge.checkmark").font(.system(size: 24, weight: .medium)).foregroundStyle(palette.accentAi)
                Text(s("sched_ai.studio.empty_hint")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                    .multilineTextAlignment(.center).frame(maxWidth: 320)
                Button(s("sched_ai.studio.generate")) { triggerGenerate() }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func draftEditorView(_ activeDraft: UnifiedScheduleRescheduleDraft) -> some View {
        let factCheck = UnifiedScheduleAiEngine.verifyTimeFacts(
            draftText: "\(activeDraft.subject)\n\(activeDraft.body)",
            selectedSlots: intent == .proposeNewSlot ? proposedSlots : [],
            recipientTimeZoneId: recipientTimeZone.rawValue
        )
        return ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                HStack(spacing: 6) {
                    sectionLabel("sched_ai.studio.subject_label")
                    Spacer()
                    if activeDraft.glossaryAppliedCount > 0 {
                        pill(sf("sched_ai.studio.glossary_pill", Int64(activeDraft.glossaryAppliedCount)), fg: palette.accentAi, bg: palette.accentAiSoft)
                    }
                    if activeDraft.isDemoFallback {
                        pill(s("sched_ai.drawer.badge_demo"), fg: palette.accentWarning, bg: palette.accentWarningSoft)
                    }
                }
                TextField("", text: Binding(get: { draft?.subject ?? "" }, set: { draft?.subject = $0 }))
                    .textFieldStyle(.plain).font(.system(size: 12, weight: .medium))
                    .padding(.horizontal, 8).padding(.vertical, 6)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.surfaceCard))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).strokeBorder(palette.borderSubtle, lineWidth: 1))

                Text(sf("sched_ai.studio.body_label", activeDraft.targetLanguage.nativeName))
                    .font(.system(size: 10.5, weight: .semibold)).foregroundStyle(palette.inkTertiary)

                TextEditor(text: Binding(get: { draft?.body ?? "" }, set: { draft?.body = $0 }))
                    .font(.system(size: 11.5)).scrollContentBackground(.hidden).padding(7)
                    .frame(minHeight: 150, maxHeight: 185)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))

                factGuardCard(factCheck)
                backTranslationCard(activeDraft)
            }.padding(PlumeMetrics.space3)
        }
    }

    private func factGuardCard(_ factCheck: UnifiedScheduleTimeFactCheck) -> some View {
        let totalCount = factCheck.verifiedTokens.count + factCheck.missingTokens.count
        let statusColor = factCheck.isAllPreserved ? palette.accentSuccess : palette.accentWarning
        let summaryText = totalCount == 0 ? s("sched_ai.studio.fact_none")
            : (factCheck.isAllPreserved ? sf("sched_ai.studio.fact_ok", Int64(factCheck.verifiedTokens.count))
               : sf("sched_ai.studio.fact_missing", Int64(factCheck.missingTokens.count)))

        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 5) {
                Image(systemName: factCheck.isAllPreserved ? "checkmark.shield.fill" : "exclamationmark.triangle.fill")
                    .font(.system(size: 10.5, weight: .semibold)).foregroundStyle(statusColor)
                Text(s("sched_ai.studio.fact_title")).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(palette.inkPrimary)
                Spacer()
                Text(summaryText).font(.system(size: 10, weight: .medium)).foregroundStyle(statusColor)
            }
            if totalCount > 0 {
                PlumeFlowLayout(horizontalSpacing: 5, verticalSpacing: 4) {
                    ForEach(factCheck.verifiedTokens, id: \.self) { factTokenChip($0, isOk: true) }
                    ForEach(factCheck.missingTokens, id: \.self) { factTokenChip($0, isOk: false) }
                }
            }
        }
        .padding(PlumeMetrics.space2).frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle.opacity(0.75)))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 0.75))
    }

    private func factTokenChip(_ token: String, isOk: Bool) -> some View {
        HStack(spacing: 3) {
            Image(systemName: isOk ? "checkmark" : "exclamationmark").font(.system(size: 8.5, weight: .bold))
            Text(token).font(.system(size: 10, design: .monospaced))
        }
        .foregroundStyle(isOk ? palette.accentSuccess : palette.accentWarning)
        .padding(.horizontal, 6).padding(.vertical, 2)
        .background(Capsule().fill(isOk ? palette.accentSuccessSoft : palette.accentWarningSoft))
    }

    private func backTranslationCard(_ activeDraft: UnifiedScheduleRescheduleDraft) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Button { PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { isBackTranslationExpanded.toggle() } } label: {
                    HStack(spacing: 5) {
                        Image(systemName: isBackTranslationExpanded ? "chevron.down" : "chevron.right")
                            .font(.system(size: 9, weight: .semibold)).foregroundStyle(palette.inkTertiary)
                        Image(systemName: "character.bubble").font(.system(size: 10.5, weight: .semibold)).foregroundStyle(palette.accentAi)
                        Text(sf("sched_ai.studio.back_title", nativeLanguage.nativeName))
                            .font(.system(size: 10.5, weight: .semibold)).foregroundStyle(palette.inkPrimary)
                    }
                }.buttonStyle(.plain)
                Spacer()
                if isBackTranslating {
                    ProgressView().controlSize(.mini)
                } else if isAiLive {
                    Button { refreshBackTranslation(for: activeDraft) } label: {
                        Label(s("sched_ai.studio.back_refresh"), systemImage: "arrow.clockwise").font(.system(size: 10, weight: .medium))
                    }.buttonStyle(.plain).foregroundStyle(palette.accentPrimary)
                }
            }
            if isBackTranslationExpanded {
                if isBackTranslating && activeDraft.backTranslation.isEmpty {
                    Text(s("sched_ai.studio.back_loading")).font(.system(size: 11)).foregroundStyle(palette.inkTertiary)
                } else if activeDraft.backTranslation.isEmpty {
                    Text(s("sched_ai.studio.back_empty")).font(.system(size: 11)).foregroundStyle(palette.inkTertiary)
                } else {
                    if !activeDraft.backTranslationSubject.isEmpty {
                        Text(activeDraft.backTranslationSubject).font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(palette.inkPrimary).textSelection(.enabled)
                    }
                    Text(activeDraft.backTranslation).font(.system(size: 11)).foregroundStyle(palette.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                }
            }
        }
        .padding(PlumeMetrics.space2 + 2).frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft.opacity(0.45)))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.accentAi.opacity(0.22), lineWidth: 0.75))
    }

    private var footerBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            if !isAiLive && !isDemoActive {
                HStack(spacing: 6) {
                    Image(systemName: "sparkles").font(.system(size: 11)).foregroundStyle(palette.accentAi)
                    Text(s("sched_ai.studio.ai_disabled_banner")).font(.system(size: 10.5)).foregroundStyle(palette.inkSecondary).lineLimit(1)
                    Button(s("sched_ai.studio.open_ai_settings")) {
                        dismiss(); store.selectedSettingsTab = .ai; openSettings()
                    }.buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                }
            }
            Spacer(minLength: PlumeMetrics.space2)
            Button { copyDraft() } label: {
                Label(s(didCopyDraft ? "sched_ai.studio.copied" : "sched_ai.studio.copy"),
                      systemImage: didCopyDraft ? "checkmark" : "doc.on.doc")
                    .plumeFont(PlumeTypography.caption).fontWeight(.medium)
            }.buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true)).disabled(draft == nil)

            Button { openInCompose() } label: {
                Label(s("sched_ai.studio.open_compose"), systemImage: "paperplane.fill")
                    .plumeFont(PlumeTypography.caption).fontWeight(.semibold)
            }.buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true)).disabled(draft == nil)
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.surfaceCard)
    }

    private func refreshProposedSlots(preservingSelection: Bool) {
        let oldSelected = Set(proposedSlots.filter(\.isSelected).map(\.id))
        var next = UnifiedScheduleAiEngine.proposeAlternativeSlots(
            for: event, existingEvents: allEvents, recipientTimeZoneId: recipientTimeZone.rawValue, locale: store.effectiveLocale
        )
        if preservingSelection && !oldSelected.isEmpty {
            for idx in next.indices { next[idx].isSelected = oldSelected.contains(next[idx].id) }
        }
        proposedSlots = next
    }

    private func triggerGenerate() {
        generationTask?.cancel(); backTranslateTask?.cancel(); errorMessage = nil
        let chosenLang = effectiveTargetLanguage, nativeLang = nativeLanguage, activeSlots = proposedSlots

        if !isAiLive {
            var localDraft = UnifiedScheduleAiEngine.demoRescheduleDraft(
                event: event, intent: intent, tone: tone, targetLanguage: chosenLang, nativeLanguage: nativeLang,
                selectedSlots: activeSlots, recipientTimeZoneId: recipientTimeZone.rawValue, userNote: userNote, locale: store.effectiveLocale
            )
            if !isDemoActive {
                localDraft = UnifiedScheduleRescheduleDraft(
                    recipientEmail: localDraft.recipientEmail, subject: localDraft.subject, body: localDraft.body,
                    backTranslation: localDraft.backTranslation, backTranslationSubject: localDraft.backTranslationSubject,
                    targetLanguage: localDraft.targetLanguage, intent: localDraft.intent, tone: localDraft.tone,
                    factCheck: localDraft.factCheck, glossaryAppliedCount: 0, isDemoFallback: false
                )
            }
            draft = localDraft
            return
        }

        let glossary = UnifiedScheduleAiEngine.activeGlossaryEntries(
            matching: [event.title, event.subtitle, userNote], isDemo: isDemoActive, localeCode: localeCode
        )
        let prompt = UnifiedScheduleAiEngine.buildReschedulePrompt(
            event: event, intent: intent, tone: tone, targetLanguage: chosenLang, selectedSlots: activeSlots,
            recipientTimeZoneId: recipientTimeZone.rawValue, userNote: userNote, glossaryEntries: glossary.entries, locale: store.effectiveLocale
        )
        isGenerating = true
        generationTask = Task { @MainActor in
            defer { isGenerating = false }
            do {
                let generated: UnifiedScheduleRescheduleDraft
                if let anchorId = resolveAnchorMessageId() {
                    let res = try await store.client.aiDraftReply(messageId: anchorId, instruction: prompt, outputLanguage: chosenLang.aiLanguageCode)
                    guard !Task.isCancelled else { return }
                    generated = UnifiedScheduleAiEngine.parseRescheduleDraft(
                        from: res.body, rawSubject: res.subject, event: event, intent: intent, tone: tone,
                        targetLanguage: chosenLang, selectedSlots: activeSlots, recipientTimeZoneId: recipientTimeZone.rawValue,
                        glossaryAppliedCount: glossary.entries.count, locale: store.effectiveLocale
                    )
                } else {
                    let seed = UnifiedScheduleAiEngine.demoRescheduleDraft(
                        event: event, intent: intent, tone: tone, targetLanguage: chosenLang, nativeLanguage: nativeLang,
                        selectedSlots: activeSlots, recipientTimeZoneId: recipientTimeZone.rawValue, userNote: userNote, locale: store.effectiveLocale
                    )
                    let tr = try await store.client.aiTranslateText(subject: seed.subject, body: seed.body, targetLanguage: chosenLang.aiLanguageCode)
                    guard !Task.isCancelled else { return }
                    let subj = tr.translatedSubject.isEmpty ? seed.subject : tr.translatedSubject
                    let body = tr.translatedBody.isEmpty ? seed.body : tr.translatedBody
                    let fact = UnifiedScheduleAiEngine.verifyTimeFacts(
                        draftText: "\(subj)\n\(body)", selectedSlots: intent == .proposeNewSlot ? activeSlots : [], recipientTimeZoneId: recipientTimeZone.rawValue
                    )
                    generated = UnifiedScheduleRescheduleDraft(
                        recipientEmail: seed.recipientEmail, subject: subj, body: body, backTranslation: "", backTranslationSubject: "",
                        targetLanguage: chosenLang, intent: intent, tone: tone, factCheck: fact, glossaryAppliedCount: glossary.entries.count, isDemoFallback: false
                    )
                }
                draft = generated
                refreshBackTranslation(for: generated)
            } catch {
                guard !Task.isCancelled else { return }
                errorMessage = error.localizedDescription
            }
        }
    }

    private func refreshBackTranslation(for currentDraft: UnifiedScheduleRescheduleDraft) {
        backTranslateTask?.cancel()
        if currentDraft.targetLanguage == nativeLanguage {
            draft?.backTranslationSubject = currentDraft.subject; draft?.backTranslation = currentDraft.body
            return
        }
        guard isAiLive else { return }
        isBackTranslating = true
        backTranslateTask = Task { @MainActor in
            defer { isBackTranslating = false }
            if let tr = try? await store.client.aiTranslateText(
                subject: currentDraft.subject, body: currentDraft.body, targetLanguage: nativeLanguage.aiLanguageCode
            ) {
                guard !Task.isCancelled else { return }
                draft?.backTranslationSubject = tr.translatedSubject; draft?.backTranslation = tr.translatedBody
            }
        }
    }

    private func resolveAnchorMessageId() -> String? {
        if let msgId = event.messageId, store.messages.contains(where: { $0.id == msgId }) { return msgId }
        return store.messages.first?.id
    }

    private func copyDraft() {
        guard let activeDraft = draft else { return }
        store.copyWithToast(value: "\(activeDraft.subject)\n\n\(activeDraft.body)", label: s("sched_ai.studio.toast_copied"))
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { didCopyDraft = true }
        copyResetTask?.cancel()
        copyResetTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.6))
            guard !Task.isCancelled else { return }
            PlumeMotion.perform(PlumeMotion.hover, reduceMotion: reduceMotion) { didCopyDraft = false }
        }
    }

    private func openInCompose() {
        guard let activeDraft = draft else { return }
        store.prepareNewCompose()
        store.composeState.to = activeDraft.recipientEmail
        store.composeState.subject = activeDraft.subject
        store.composeState.body = activeDraft.body
        store.composeState.suggestedTranslateLanguage = activeDraft.targetLanguage
        openWindow(id: "compose")
        dismiss()
    }

    private func sectionLabel(_ key: String) -> some View {
        Text(s(key)).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(palette.inkTertiary)
    }

    private func pill(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text).font(.system(size: 10, weight: .medium)).foregroundStyle(fg)
            .padding(.horizontal, 7).padding(.vertical, 2).background(Capsule().fill(bg))
            .lineLimit(1).fixedSize(horizontal: true, vertical: false)
    }
}
