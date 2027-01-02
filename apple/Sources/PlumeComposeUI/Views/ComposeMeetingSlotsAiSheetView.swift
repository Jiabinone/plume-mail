import AppKit
import PlumeAppCore
import PlumeClient
import PlumeComposeKit
import PlumeModels
import SwiftUI

/// Two-pane 780×560 Atelier studio for ranking cross-timezone meeting slot fairness,
/// generating culturally calibrated multilingual proposals, and verifying every timestamp
/// with the Time/Date/Timezone Fact Guard and live native back-translation.
struct ComposeMeetingSlotsAiSheetView: View {
    @Bindable var store: AppStore
    let openSlots: [MeetingCandidateSlot]
    @Binding var selectedSlotIds: Set<String>
    let primaryTimeZone: TimeZone
    @Binding var secondaryTimeZoneId: String?
    let inferredRecipientTimeZones: [TimeZone]
    let anchorDate: Date
    let isDemoActive: Bool
    let onInsertProposal: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var targetLanguage: TranslationTargetLanguage
    @State private var register: MeetingProposalRegister = .warmCollaborative
    @State private var layout: MeetingProposalLayout = .targetLanguageOnly
    @State private var proposalResult: MeetingSlotsAiProposalResult? = nil
    @State private var editedProposalText: String = ""
    @State private var isGenerating: Bool = false
    @State private var errorMessage: String? = nil
    @State private var copiedFeedback: Bool = false
    @State private var generationTask: Task<Void, Never>? = nil
    @State private var copyFeedbackTask: Task<Void, Never>? = nil

    init(
        store: AppStore,
        openSlots: [MeetingCandidateSlot],
        selectedSlotIds: Binding<Set<String>>,
        primaryTimeZone: TimeZone,
        secondaryTimeZoneId: Binding<String?>,
        inferredRecipientTimeZones: [TimeZone],
        anchorDate: Date,
        isDemoActive: Bool,
        onInsertProposal: @escaping (String) -> Void
    ) {
        self.store = store
        self.openSlots = openSlots
        self._selectedSlotIds = selectedSlotIds
        self.primaryTimeZone = primaryTimeZone
        self._secondaryTimeZoneId = secondaryTimeZoneId
        self.inferredRecipientTimeZones = inferredRecipientTimeZones
        self.anchorDate = anchorDate
        self.isDemoActive = isDemoActive
        self.onInsertProposal = onInsertProposal

        let initialLang = ComposeMeetingSlotsAiEngine.inferTargetLanguage(
            to: store.composeState.to,
            cc: store.composeState.cc,
            subject: store.composeState.subject,
            body: store.composeState.body,
            replyContext: store.selectedDetail?.textBody,
            uiLocaleCode: store.effectiveLocaleCode,
            suggestedLanguage: store.composeState.suggestedTranslateLanguage
        )
        _targetLanguage = State(initialValue: initialLang)
    }

    private var localeCode: String { store.effectiveLocaleCode }
    private var isAiLive: Bool { store.settings.ai.enabled }

    private var effectiveSecondaryTimeZone: TimeZone? {
        MeetingTimezonePreset.resolveTimeZone(id: secondaryTimeZoneId) ?? inferredRecipientTimeZones.first
    }

    private var rankedSlots: [RankedMeetingSlot] {
        ComposeMeetingSlotsAiEngine.rankSlots(
            slots: openSlots,
            primaryTimeZone: primaryTimeZone,
            secondaryTimeZone: effectiveSecondaryTimeZone,
            inferredRecipientTimeZones: inferredRecipientTimeZones,
            localeCode: localeCode
        )
    }

    private var selectedRankedSlots: [RankedMeetingSlot] {
        rankedSlots
            .filter { selectedSlotIds.contains($0.slotId) }
            .sorted { $0.startDate < $1.startDate }
    }

    private var liveFactGuard: MeetingSlotsFactGuardReport {
        ComposeMeetingSlotsAiEngine.verifyFactGuard(
            proposalText: editedProposalText,
            selectedSlots: selectedRankedSlots,
            primaryTimeZone: primaryTimeZone,
            secondaryTimeZone: effectiveSecondaryTimeZone
        )
    }

    private func l(_ key: String) -> String {
        ComposeMeetingSlotsAiL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        let locale = Locale(identifier: isZh ? "zh_Hans" : "en")
        return String(format: l(key), locale: locale, arguments: args)
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            HStack(spacing: 0) {
                leftPane.frame(width: 312)
                Rectangle().fill(palette.borderSubtle).frame(width: 1)
                rightPane.frame(maxWidth: .infinity)
            }
            .frame(maxHeight: .infinity)
            SettingsFooterBar { footerContent }
        }
        .frame(width: 780, height: 560)
        .background(palette.canvasDetail)
        .task {
            TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
            if selectedSlotIds.isEmpty, !rankedSlots.isEmpty {
                let golden = ComposeMeetingSlotsAiEngine.pickGoldenSlots(
                    from: rankedSlots,
                    maxCount: 3,
                    primaryTimeZone: primaryTimeZone
                )
                selectedSlotIds = Set(golden.map(\.slotId))
            }
            triggerGeneration(forceRefresh: false)
        }
        .onChange(of: targetLanguage) { _, _ in triggerGeneration(forceRefresh: false) }
        .onChange(of: register) { _, _ in triggerGeneration(forceRefresh: false) }
        .onChange(of: layout) { _, _ in triggerGeneration(forceRefresh: false) }
        .onChange(of: secondaryTimeZoneId) { _, _ in triggerGeneration(forceRefresh: false) }
        .onChange(of: selectedSlotIds) { _, _ in triggerGeneration(forceRefresh: false) }
        .onDisappear {
            generationTask?.cancel()
            generationTask = nil
            copyFeedbackTask?.cancel()
            copyFeedbackTask = nil
        }
    }

    // MARK: - Header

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
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                Text(l("meeting_slots_ai.sheet.title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                Text(l("meeting_slots_ai.sheet.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            if let result = proposalResult {
                if result.fromCache {
                    statusPill(l("meeting_slots_ai.badge.cached"), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                } else if result.usedLiveAi {
                    statusPill(l("meeting_slots_ai.badge.live"), fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
                } else if result.isDemo || isDemoActive {
                    statusPill(l("meeting_slots_ai.badge.demo"), fg: palette.accentAi, bg: palette.accentAiSoft)
                } else {
                    statusPill(l("meeting_slots_ai.badge.local"), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
                }
            }

            let glossaryCount = TranslationGlossaryStore.shared.enabledCount
            if glossaryCount > 0 {
                statusPill(
                    lf("meeting_slots_ai.badge.glossary_fmt", Int64(glossaryCount)),
                    fg: palette.accentPrimary,
                    bg: palette.accentPrimarySoft
                )
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasList)
    }

    // MARK: - Left Pane (Fairness Ranking & Language Settings)

    private var leftPane: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            HStack(spacing: 6) {
                Text(l("meeting_slots_ai.left.slots_title"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkSecondary)
                Spacer(minLength: 4)
                Text(
                    lf(
                        "meeting_slots_ai.left.slots_selected_fmt",
                        Int64(selectedSlotIds.count),
                        Int64(MeetingAvailabilityConfig.maxSelectedSlots)
                    )
                )
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)

                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        let golden = ComposeMeetingSlotsAiEngine.pickGoldenSlots(
                            from: rankedSlots,
                            maxCount: 3,
                            primaryTimeZone: primaryTimeZone
                        )
                        selectedSlotIds = Set(golden.map(\.slotId))
                    }
                } label: {
                    Text(l("meeting_slots_ai.drawer.pick_golden"))
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(palette.accentSuccess)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2.5)
                        .background(Capsule().fill(palette.accentSuccessSoft))
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
                .disabled(rankedSlots.isEmpty)
            }

            if rankedSlots.isEmpty {
                Text(l("meeting_slots_ai.left.empty_slots"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkTertiary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
            } else {
                ScrollView(.vertical, showsIndicators: true) {
                    VStack(spacing: 6) {
                        ForEach(rankedSlots.prefix(18)) { slot in
                            rankedSlotCard(slot)
                        }
                    }
                    .padding(.vertical, 2)
                }
                .frame(maxHeight: 225)
            }

            settingsCard
            Spacer(minLength: 0)
        }
        .padding(PlumeMetrics.space3 + 2)
        .background(palette.canvasList.opacity(0.65))
    }

    private func rankedSlotCard(_ slot: RankedMeetingSlot) -> some View {
        let isSelected = selectedSlotIds.contains(slot.slotId)
        let atLimit = !isSelected && selectedSlotIds.count >= MeetingAvailabilityConfig.maxSelectedSlots
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)

        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                if isSelected {
                    selectedSlotIds.remove(slot.slotId)
                } else if selectedSlotIds.count < MeetingAvailabilityConfig.maxSelectedSlots {
                    selectedSlotIds.insert(slot.slotId)
                }
            }
        } label: {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkTertiary)

                    Text(slot.primaryFormatted)
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)

                    Spacer(minLength: 4)

                    Text("\(slot.fairnessScore)")
                        .font(.system(size: 10, weight: .bold).monospacedDigit())
                        .foregroundStyle(gradeStyle(slot.grade).fg)
                        .padding(.horizontal, 5.5)
                        .padding(.vertical, 1.5)
                        .background(Capsule().fill(gradeStyle(slot.grade).bg))
                }

                if let sec = slot.secondaryFormatted {
                    HStack(spacing: 5) {
                        Text(sec).font(.system(size: 10.5).monospacedDigit()).foregroundStyle(palette.inkSecondary).lineLimit(1)
                        Spacer(minLength: 4)
                        Text(slot.grade.localizedLabel(localeCode: localeCode))
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundStyle(gradeStyle(slot.grade).fg)
                    }
                    .padding(.leading, 18)
                }

                Text(slot.tradeOffNoteBilingual)
                    .font(.system(size: 10)).foregroundStyle(palette.inkTertiary).lineLimit(2).padding(.leading, 18)
            }
            .padding(.horizontal, 8).padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(shape.fill(isSelected ? palette.accentPrimarySoft : palette.surfaceCard))
            .overlay(shape.strokeBorder(isSelected ? palette.accentPrimary.opacity(0.45) : palette.borderSubtle, lineWidth: 1))
            .contentShape(shape)
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.98))
        .focusEffectDisabled().disabled(atLimit).opacity(atLimit ? 0.45 : 1)
    }

    private var settingsCard: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
        let currentPreset = MeetingTimezonePreset.from(timeZoneId: secondaryTimeZoneId)
        return VStack(alignment: .leading, spacing: 8) {
            Text(l("meeting_slots_ai.left.settings_title"))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkSecondary)

            HStack(spacing: 6) {
                Text(ComposeMeetingTimesL10n.string("meeting.controls.secondary_tz", localeCode: localeCode))
                    .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                Spacer(minLength: 4)
                Menu {
                    ForEach(MeetingTimezonePreset.allCases) { preset in
                        Button { secondaryTimeZoneId = preset.timeZoneId } label: {
                            if currentPreset == preset {
                                Label(preset.displayLabel(localeCode: localeCode, referenceDate: anchorDate), systemImage: "checkmark")
                            } else {
                                Text(preset.displayLabel(localeCode: localeCode, referenceDate: anchorDate))
                            }
                        }
                    }
                } label: {
                    compactMenuLabel(currentPreset.displayLabel(localeCode: localeCode, referenceDate: anchorDate), bold: false)
                }
                .menuStyle(.borderlessButton)
            }

            HStack(spacing: 6) {
                Text(l("meeting_slots_ai.left.target_lang"))
                    .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                Spacer(minLength: 4)
                Menu {
                    ForEach(TranslationTargetLanguage.allCases) { lang in
                        Button("\(lang.meetingSlotsShortCode) · \(lang.nativeName)") { targetLanguage = lang }
                    }
                } label: {
                    compactMenuLabel("\(targetLanguage.meetingSlotsShortCode) · \(targetLanguage.nativeName)", bold: true)
                }
                .menuStyle(.borderlessButton)
            }

            Picker("", selection: $register) {
                ForEach(MeetingProposalRegister.allCases) { Text($0.localizedLabel(localeCode: localeCode)).tag($0) }
            }
            .labelsHidden().pickerStyle(.segmented).controlSize(.small)

            Picker("", selection: $layout) {
                ForEach(MeetingProposalLayout.allCases) { Text($0.localizedLabel(localeCode: localeCode)).tag($0) }
            }
            .labelsHidden().pickerStyle(.segmented).controlSize(.small)

            if isGenerating {
                Button { cancelGeneration() } label: {
                    Label(l("meeting_slots_ai.left.cancel"), systemImage: "xmark.circle").frame(maxWidth: .infinity)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            } else {
                Button { triggerGeneration(forceRefresh: true) } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "wand.and.stars").font(.system(size: 11, weight: .semibold))
                        Text(proposalResult == nil ? l("meeting_slots_ai.left.generate") : l("meeting_slots_ai.left.regenerate"))
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .disabled(selectedRankedSlots.isEmpty)
            }
        }
        .padding(10)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func compactMenuLabel(_ text: String, bold: Bool) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1)
        return HStack(spacing: 4) {
            Text(text).plumeFont(PlumeTypography.timestamp).fontWeight(bold ? .semibold : .medium)
                .foregroundStyle(palette.inkPrimary).lineLimit(1)
            Image(systemName: "chevron.down").font(.system(size: 8)).foregroundStyle(palette.inkTertiary)
        }
        .padding(.horizontal, 7).padding(.vertical, 3.5)
        .background(shape.fill(palette.surfaceSubtle))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Right Pane (Proposal Editor, Fact Guard, Back-Translation & Etiquette)

    private var rightPane: some View {
        ScrollView(.vertical, showsIndicators: true) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                if !isAiLive && !isDemoActive {
                    aiDisabledBanner
                }
                if let errorMessage, !errorMessage.isEmpty {
                    errorBanner(errorMessage)
                }

                factGuardStrip

                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Text(l("meeting_slots_ai.right.proposal_label"))
                            .plumeFont(PlumeTypography.sectionHeader)
                            .foregroundStyle(palette.inkSecondary)
                        Spacer()
                        if isGenerating {
                            ProgressView().controlSize(.small)
                        }
                    }

                    if selectedRankedSlots.isEmpty {
                        Text(l("meeting_slots_ai.right.proposal_empty"))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkTertiary)
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                    } else {
                        TextEditor(text: $editedProposalText)
                            .font(.system(size: 12.5))
                            .scrollContentBackground(.hidden)
                            .foregroundStyle(palette.inkPrimary)
                            .padding(8)
                            .frame(minHeight: 158, maxHeight: 196)
                            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderStrong.opacity(0.65), lineWidth: 1))
                    }
                }

                if let result = proposalResult {
                    backTranslationCard(result)
                    etiquetteCard(result)
                }
            }
            .padding(PlumeMetrics.space4)
        }
        .background(palette.canvasDetail)
    }

    private var factGuardStrip: some View {
        let guardReport = liveFactGuard
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        let isEmpty = selectedRankedSlots.isEmpty
        let ok = !isEmpty && guardReport.isClean

        return HStack(spacing: 8) {
            Image(systemName: isEmpty ? "clock" : (ok ? "checkmark.seal.fill" : "exclamationmark.triangle.fill"))
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(isEmpty ? palette.inkTertiary : (ok ? palette.accentSuccess : palette.accentWarning))

            VStack(alignment: .leading, spacing: 1) {
                Text(l("meeting_slots_ai.right.fact_guard_title"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                Text(
                    isEmpty
                        ? l("meeting_slots_ai.right.fact_guard_empty")
                        : (
                            ok
                                ? lf("meeting_slots_ai.right.fact_guard_clean_fmt", Int64(guardReport.matchedCount), Int64(guardReport.totalCount))
                                : lf("meeting_slots_ai.right.fact_guard_drift_fmt", guardReport.missingTokens.prefix(4).joined(separator: ", "))
                        )
                )
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(isEmpty ? palette.inkTertiary : (ok ? palette.accentSuccess : palette.accentWarning))
                .lineLimit(2)
            }

            Spacer(minLength: 4)

            if !isEmpty && !ok && !isGenerating {
                Button(l("meeting_slots_ai.left.regenerate")) {
                    triggerGeneration(forceRefresh: true)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(shape.fill(isEmpty ? palette.surfaceSubtle : (ok ? palette.accentSuccessSoft.opacity(0.6) : palette.accentWarningSoft.opacity(0.65))))
        .overlay(shape.strokeBorder((isEmpty ? palette.borderSubtle : (ok ? palette.accentSuccess : palette.accentWarning)).opacity(0.32), lineWidth: 1))
    }

    private func backTranslationCard(_ result: MeetingSlotsAiProposalResult) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Image(systemName: "arrow.triangle.2.circlepath")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
                Text(l("meeting_slots_ai.right.back_translation_title"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
            }
            Text(l("meeting_slots_ai.right.back_translation_subtitle"))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)

            Text(result.backTranslationText)
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkPrimary)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.accentAi.opacity(0.24), lineWidth: 1))
        }
        .padding(10)
        .background(shape.fill(palette.accentAiSoft.opacity(0.42)))
        .overlay(shape.strokeBorder(palette.accentAi.opacity(0.20), lineWidth: 1))
    }

    private func etiquetteCard(_ result: MeetingSlotsAiProposalResult) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
        return HStack(alignment: .top, spacing: 8) {
            Image(systemName: "lightbulb.fill")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(palette.accentPrimary)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 2) {
                Text(l("meeting_slots_ai.right.etiquette_title"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                Text(result.etiquetteTipBilingual)
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private var aiDisabledBanner: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return HStack(spacing: 8) {
            Image(systemName: "sparkles.rectangle.stack")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.accentWarning)
            VStack(alignment: .leading, spacing: 1) {
                Text(l("meeting_slots_ai.disabled.title"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                Text(l("meeting_slots_ai.disabled.subtitle"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
            }
            Spacer(minLength: 4)
            Button(l("meeting_slots_ai.disabled.open_settings")) {
                store.selectedSettingsTab = .ai
                dismiss()
                openSettings()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
        }
        .padding(9)
        .background(shape.fill(palette.accentWarningSoft.opacity(0.6)))
        .overlay(shape.strokeBorder(palette.accentWarning.opacity(0.32), lineWidth: 1))
    }

    // MARK: - Footer

    @ViewBuilder
    private var footerContent: some View {
        Button {
            copyProposalToPasteboard()
        } label: {
            Label(
                copiedFeedback ? l("meeting_slots_ai.footer.copied") : l("meeting_slots_ai.footer.copy"),
                systemImage: copiedFeedback ? "checkmark" : "doc.on.doc"
            )
        }
        .buttonStyle(SettingsActionButtonStyle(variant: .secondary))
        .disabled(editedProposalText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

        Spacer(minLength: 8)

        Button(l("meeting_slots_ai.footer.close")) {
            cancelGeneration()
            dismiss()
        }
        .buttonStyle(SettingsActionButtonStyle(variant: .secondary))
        .keyboardShortcut(.escape, modifiers: [])

        Button {
            let trimmed = editedProposalText.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return }
            dismiss()
            onInsertProposal(trimmed)
        } label: {
            Label(l("meeting_slots_ai.footer.insert"), systemImage: "text.insert")
        }
        .buttonStyle(SettingsActionButtonStyle(variant: .primary))
        .disabled(editedProposalText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }

    // MARK: - Async AI & Caching Orchestration

    private func triggerGeneration(forceRefresh: Bool) {
        generationTask?.cancel()
        generationTask = Task {
            await generateProposal(forceRefresh: forceRefresh)
        }
    }

    private func cancelGeneration() {
        generationTask?.cancel()
        generationTask = nil
        isGenerating = false
    }

    @MainActor
    private func generateProposal(forceRefresh: Bool) async {
        let slots = selectedRankedSlots
        guard !slots.isEmpty else {
            proposalResult = nil
            editedProposalText = ""
            errorMessage = nil
            return
        }

        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
        let glossaryEntries = TranslationGlossaryStore.shared.enabledEntries
        let glossaryFp = TranslationGlossaryStore.shared.glossaryFingerprint
        let glossaryParams = TranslationGlossaryStore.shared.rpcGlossaryParams

        errorMessage = nil
        isGenerating = true
        defer { isGenerating = false }

        let rawCandidateSlots = slots.map(\.candidateSlot)
        let secTz = effectiveSecondaryTimeZone
        let cacheKey = ComposeMeetingSlotsAiEngine.cacheKey(
            slots: rawCandidateSlots,
            primaryTimeZone: primaryTimeZone,
            secondaryTimeZone: secTz,
            targetLanguage: targetLanguage,
            register: register,
            layout: layout,
            glossaryFingerprint: glossaryFp,
            uiLocale: localeCode
        )

        if !forceRefresh, !isDemoActive,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           var cached = ComposeMeetingSlotsAiEngine.decodeCacheEnvelope(from: cachedJson),
           !(isAiLive && !cached.usedLiveAi) {
            guard !Task.isCancelled else { return }
            cached.fromCache = true
            proposalResult = cached
            editedProposalText = cached.fullInsertableText
            return
        }

        if isDemoActive || !isAiLive {
            applyLocalFallback(slots: slots, secondaryTimeZone: secTz, glossaryCount: glossaryEntries.count)
            return
        }

        do {
            let prompt = ComposeMeetingSlotsAiEngine.buildProposalPrompt(
                rankedSlots: slots, primaryTimeZone: primaryTimeZone, secondaryTimeZone: secTz,
                targetLanguage: targetLanguage, register: register, layout: layout,
                composeSubject: store.composeState.subject, glossaryEntries: glossaryEntries, uiLocaleCode: localeCode
            )
            let completed = try await store.client.aiCompleteText(
                system: "Compose Meeting Slots Proposal", prompt: prompt, scenario: "compose",
                outputLanguage: targetLanguage.aiLanguageCode, responseFormat: "json", glossary: glossaryParams
            )
            guard !Task.isCancelled else { return }

            let parsed = ComposeMeetingSlotsAiEngine.parseAiProposalResponse(
                rawText: completed.text, rankedSlots: slots, primaryTimeZone: primaryTimeZone,
                secondaryTimeZone: secTz, targetLanguage: targetLanguage, register: register, layout: layout,
                uiLocaleCode: localeCode, glossaryCount: glossaryEntries.count, usedLiveAi: true
            )
            proposalResult = parsed
            editedProposalText = parsed.fullInsertableText
            if let encoded = ComposeMeetingSlotsAiEngine.encodeCacheEnvelope(parsed) {
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
        } catch {
            guard !Task.isCancelled else { return }
            if AiBriefingHelper.isNotConfiguredError(error.localizedDescription) {
                applyLocalFallback(slots: slots, secondaryTimeZone: secTz, glossaryCount: glossaryEntries.count)
            } else {
                errorMessage = lf("meeting_slots_ai.error.request_fmt", error.localizedDescription)
            }
        }
    }

    private func applyLocalFallback(slots: [RankedMeetingSlot], secondaryTimeZone: TimeZone?, glossaryCount: Int) {
        let localResult = ComposeMeetingSlotsAiEngine.buildDemoOrLocalProposal(
            rankedSlots: slots, primaryTimeZone: primaryTimeZone, secondaryTimeZone: secondaryTimeZone,
            targetLanguage: targetLanguage, register: register, layout: layout,
            uiLocaleCode: localeCode, glossaryCount: glossaryCount, isDemo: isDemoActive
        )
        proposalResult = localResult
        editedProposalText = localResult.fullInsertableText
    }

    // MARK: - Helpers

    private func copyProposalToPasteboard() {
        let payload = editedProposalText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !payload.isEmpty else { return }
        let pb = NSPasteboard.general; pb.clearContents(); pb.setString(payload, forType: .string)
        copiedFeedback = true
        copyFeedbackTask?.cancel()
        copyFeedbackTask = Task {
            try? await Task.sleep(nanoseconds: 1_800_000_000)
            guard !Task.isCancelled else { return }
            copiedFeedback = false
        }
    }

    private func statusPill(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold)).foregroundStyle(fg)
            .padding(.horizontal, 7).padding(.vertical, 2.5)
            .background(Capsule().fill(bg)).lineLimit(1)
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 11)).foregroundStyle(palette.accentDanger)
            Text(message).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.accentDanger)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(8).frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentDangerSoft))
    }

    private func gradeStyle(_ grade: MeetingSlotFairnessGrade) -> (fg: Color, bg: Color) {
        switch grade {
        case .goldenOverlap: (palette.accentSuccess, palette.accentSuccessSoft)
        case .balanced: (palette.accentPrimary, palette.accentPrimarySoft)
        case .stretchForRemote: (palette.accentWarning, palette.accentWarningSoft)
        case .offHours: (palette.accentDanger, palette.accentDangerSoft)
        }
    }
}
