import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// Dedicated 780×580 studio sheet for drafting cross-language SaaS cancellation & negotiation emails
/// with native-language back-translation verification, deterministic factual checks, and Compose handoff.
struct RenewalAiNegotiationSheetView: View {
    @Bindable var store: AppStore
    let item: RenewalRadarItem
    let initialIntent: RenewalAiPlaybookIntent

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var intent: RenewalAiPlaybookIntent
    @State private var tone: RenewalAiTone = .diplomatic
    @State private var targetLanguageOverride: RenewalAiLanguage? = nil
    @State private var userNote: String = ""
    @State private var draft: RenewalAiNegotiationDraft? = nil
    @State private var isGenerating: Bool = false
    @State private var isBackTranslating: Bool = false
    @State private var errorMessage: String? = nil
    @State private var didCopyDraft: Bool = false
    @State private var generationTask: Task<Void, Never>? = nil
    @State private var backTranslateTask: Task<Void, Never>? = nil
    @State private var copyResetTask: Task<Void, Never>? = nil

    init(store: AppStore, item: RenewalRadarItem, initialIntent: RenewalAiPlaybookIntent) {
        self.store = store
        self.item = item
        self.initialIntent = initialIntent
        _intent = State(initialValue: initialIntent)
    }

    private var localeCode: String { store.effectiveLocaleCode }
    private var isAiLive: Bool { store.settings.ai.enabled }
    private var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }
    private var canGenerate: Bool { isAiLive || isDemoActive }
    private var detectedVendorLanguage: RenewalAiLanguage {
        RenewalAiStudioEngine.detectVendorLanguage(for: item)
    }
    private var effectiveTargetLanguage: RenewalAiLanguage {
        targetLanguageOverride ?? detectedVendorLanguage
    }
    private var nativeLanguage: RenewalAiLanguage {
        RenewalAiLanguage.from(code: localeCode)
    }

    private func s(_ key: String) -> String {
        RenewalAiStudioL10n.string(key, localeCode: localeCode)
    }

    private func sf(_ key: String, _ args: CVarArg...) -> String {
        String(format: RenewalAiStudioL10n.string(key, localeCode: localeCode), locale: Locale(identifier: localeCode), arguments: args)
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)
            vendorContextStrip
            Divider().overlay(palette.borderSubtle)
            HStack(spacing: 0) {
                leftControlsColumn
                    .frame(width: 268)
                Divider().overlay(palette.borderSubtle)
                rightDraftColumn
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            Divider().overlay(palette.borderSubtle)
            footerBar
        }
        .frame(width: 780, height: 580)
        .background(palette.canvasDetail)
        .onAppear {
            if (isDemoActive || item.isDemoItem) && draft == nil {
                triggerGenerate()
            }
        }
        .onDisappear {
            generationTask?.cancel(); generationTask = nil
            backTranslateTask?.cancel(); backTranslateTask = nil
            copyResetTask?.cancel(); copyResetTask = nil
        }
    }

    // MARK: - Header & Vendor Context Strip

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "bubble.left.and.text.bubble.right.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 1.5) {
                Text(s("renewal_ai.studio.title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                Text(s("renewal_ai.studio.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            Button { dismiss() } label: {
                Text(s("renewal_ai.studio.close"))
                    .plumeFont(PlumeTypography.caption).fontWeight(.medium)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.canvasDetail)
    }

    private var vendorContextStrip: some View {
        let urgencyTint: Color = switch item.urgency {
        case .urgent: palette.accentDanger
        case .upcoming: palette.accentWarning
        case .active: palette.accentPrimary
        case .reviewed: palette.accentSuccess
        case .cancelled: palette.inkTertiary
        }
        let urgencySoft: Color = switch item.urgency {
        case .urgent: palette.accentDangerSoft
        case .upcoming: palette.accentWarningSoft
        case .active: palette.accentPrimarySoft
        case .reviewed: palette.accentSuccessSoft
        case .cancelled: palette.surfaceSubtle
        }

        return HStack(spacing: 8) {
            Text(item.vendorName)
                .plumeFont(PlumeTypography.cardTitle)
                .foregroundStyle(palette.inkPrimary)
            pill(item.planHint, fg: palette.inkSecondary, bg: palette.surfaceSubtle)
            Label(item.cadence.localizedTitle(localeCode: localeCode), systemImage: item.cadence.systemImage)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(palette.inkSecondary)
                .padding(.horizontal, 7)
                .padding(.vertical, 2.5)
                .background(Capsule().fill(palette.surfaceSubtle))

            Spacer(minLength: 8)

            Text(item.formattedAmount ?? RenewalRadarL10n.string("radar.amount.unknown", localeCode: localeCode))
                .plumeFont(PlumeTypography.callout)
                .fontWeight(.semibold)
                .monospacedDigit()
                .foregroundStyle(palette.inkPrimary)
            Text("·")
                .foregroundStyle(palette.inkTertiary)
            Text(item.formattedRenewalDate())
                .plumeFont(PlumeTypography.timestamp)
                .monospacedDigit()
                .foregroundStyle(palette.inkSecondary)
            Text(RenewalRadarEngine.countdownText(days: item.daysUntilRenewal, localeCode: localeCode))
                .font(.system(size: 10.5, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(urgencyTint)
                .padding(.horizontal, 7)
                .padding(.vertical, 2.5)
                .background(Capsule().fill(urgencySoft))
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, 8)
        .background(palette.canvasList.opacity(0.65))
    }

    // MARK: - Left Controls Column

    private var leftControlsColumn: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(s("renewal_ai.studio.playbook_section"))
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)
                    ForEach(RenewalAiPlaybookIntent.allCases) { option in
                        intentRow(option)
                    }
                }

                VStack(alignment: .leading, spacing: 5) {
                    Text(s("renewal_ai.studio.tone_section"))
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 5), GridItem(.flexible(), spacing: 5)], spacing: 5) {
                        ForEach(RenewalAiTone.allCases) { t in
                            toneChip(t)
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(s("renewal_ai.studio.target_lang_section"))
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)
                    Picker("", selection: $targetLanguageOverride) {
                        Text(sf("renewal_ai.studio.auto_detected", detectedVendorLanguage.nativeName))
                            .tag(Optional<RenewalAiLanguage>.none)
                        ForEach(RenewalAiLanguage.allCases) { lang in
                            Text(lang.nativeName).tag(Optional(lang))
                        }
                    }
                    .labelsHidden()
                    .controlSize(.small)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(s("renewal_ai.studio.note_section"))
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)
                    TextField(s("renewal_ai.studio.note_placeholder"), text: $userNote, axis: .vertical)
                        .textFieldStyle(.plain)
                        .font(.system(size: 11))
                        .lineLimit(3...5)
                        .padding(7)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.surfaceSubtle))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).strokeBorder(palette.borderSubtle, lineWidth: 0.75))
                }

                Button { triggerGenerate() } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "sparkles").font(.system(size: 11, weight: .semibold))
                        Text(s(draft == nil ? "renewal_ai.studio.generate" : "renewal_ai.studio.regenerate"))
                            .plumeFont(PlumeTypography.caption).fontWeight(.semibold)
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .disabled(isGenerating || !canGenerate)
            }
            .padding(PlumeMetrics.space3)
        }
        .background(palette.surfaceCard.opacity(0.65))
    }

    private func intentRow(_ option: RenewalAiPlaybookIntent) -> some View {
        let active = intent == option
        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { intent = option }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: option.systemImage)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(active ? palette.accentPrimary : palette.inkSecondary)
                VStack(alignment: .leading, spacing: 1) {
                    Text(option.localizedTitle(localeCode: localeCode))
                        .font(.system(size: 11, weight: active ? .semibold : .medium))
                        .foregroundStyle(palette.inkPrimary)
                    Text(option.localizedSubtitle(localeCode: localeCode))
                        .font(.system(size: 9.5))
                        .foregroundStyle(palette.inkTertiary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 5)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(active ? palette.accentPrimarySoft : palette.surfaceSubtle.opacity(0.65)))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).strokeBorder(active ? palette.accentPrimary.opacity(0.45) : palette.borderSubtle, lineWidth: 0.75))
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
    }

    private func toneChip(_ option: RenewalAiTone) -> some View {
        let active = tone == option
        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { tone = option }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: option.systemImage).font(.system(size: 10, weight: .medium))
                Text(option.localizedTitle(localeCode: localeCode))
                    .font(.system(size: 10.5, weight: active ? .semibold : .medium))
                    .lineLimit(1)
            }
            .foregroundStyle(active ? palette.accentPrimary : palette.inkSecondary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 5)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(active ? palette.accentPrimarySoft : palette.surfaceSubtle.opacity(0.65)))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).strokeBorder(active ? palette.accentPrimary.opacity(0.45) : palette.borderSubtle, lineWidth: 0.75))
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
    }

    // MARK: - Right Draft & Verification Column

    @ViewBuilder
    private var rightDraftColumn: some View {
        if isGenerating {
            VStack(spacing: PlumeMetrics.space2) {
                ProgressView().controlSize(.regular)
                Text(s("renewal_ai.studio.generating"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let errorMessage {
            VStack(spacing: PlumeMetrics.space2) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(palette.accentDanger)
                Text(errorMessage)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.accentDanger)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, PlumeMetrics.space4)
                Button(s("renewal_ai.studio.retry")) { triggerGenerate() }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let activeDraft = draft {
            draftEditorView(activeDraft)
        } else {
            VStack(spacing: PlumeMetrics.space2) {
                Image(systemName: "text.badge.checkmark")
                    .font(.system(size: 24, weight: .medium))
                    .foregroundStyle(palette.accentAi)
                Text(s("renewal_ai.studio.empty_hint"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 320)
                Button(s("renewal_ai.studio.generate")) { triggerGenerate() }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                    .disabled(!canGenerate)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func draftEditorView(_ activeDraft: RenewalAiNegotiationDraft) -> some View {
        let checks = RenewalAiStudioEngine.verifyFactualPreservation(
            item: item,
            subject: activeDraft.subject,
            body: activeDraft.body,
            localeCode: localeCode
        )
        let missingCount = checks.filter { !$0.preserved }.count

        return ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                HStack(spacing: 6) {
                    Text(s("renewal_ai.studio.subject_label"))
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)
                    Spacer()
                    if activeDraft.glossaryAppliedCount > 0 {
                        pill(sf("renewal_ai.studio.glossary_pill", Int64(activeDraft.glossaryAppliedCount)), fg: palette.accentAi, bg: palette.accentAiSoft)
                    }
                    if activeDraft.isDemoFallback {
                        pill(s("renewal_ai.drawer.badge_demo"), fg: palette.accentWarning, bg: palette.accentWarningSoft)
                    }
                }

                TextField("", text: Binding(
                    get: { draft?.subject ?? "" },
                    set: { draft?.subject = $0 }
                ))
                .textFieldStyle(.plain)
                .font(.system(size: 12, weight: .medium))
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.surfaceCard))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).strokeBorder(palette.borderSubtle, lineWidth: 1))

                Text(sf("renewal_ai.studio.body_label", activeDraft.targetLanguage.nativeName))
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(palette.inkTertiary)

                TextEditor(text: Binding(
                    get: { draft?.body ?? "" },
                    set: { draft?.body = $0 }
                ))
                .font(.system(size: 11.5))
                .scrollContentBackground(.hidden)
                .padding(7)
                .frame(minHeight: 155, maxHeight: 195)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))

                backTranslationCard(activeDraft)
                factualVerificationCard(checks: checks, missingCount: missingCount)
            }
            .padding(PlumeMetrics.space3)
        }
    }

    private func backTranslationCard(_ activeDraft: RenewalAiNegotiationDraft) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Image(systemName: "character.bubble")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
                Text(sf("renewal_ai.studio.back_title", nativeLanguage.nativeName))
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(palette.inkPrimary)
                Spacer()
                if isBackTranslating {
                    ProgressView().controlSize(.mini)
                } else if isAiLive {
                    Button {
                        refreshBackTranslation(for: activeDraft)
                    } label: {
                        Label(s("renewal_ai.studio.back_refresh"), systemImage: "arrow.clockwise")
                            .font(.system(size: 10, weight: .medium))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(palette.accentPrimary)
                }
            }

            if isBackTranslating && activeDraft.backTranslationBody.isEmpty {
                Text(s("renewal_ai.studio.back_loading"))
                    .font(.system(size: 11))
                    .foregroundStyle(palette.inkTertiary)
            } else if activeDraft.backTranslationBody.isEmpty {
                Text(s("renewal_ai.studio.back_empty"))
                    .font(.system(size: 11))
                    .foregroundStyle(palette.inkTertiary)
            } else {
                if !activeDraft.backTranslationSubject.isEmpty {
                    Text(activeDraft.backTranslationSubject)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(palette.inkPrimary)
                        .textSelection(.enabled)
                }
                Text(activeDraft.backTranslationBody)
                    .font(.system(size: 11))
                    .foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
        }
        .padding(PlumeMetrics.space2 + 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft.opacity(0.45)))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.accentAi.opacity(0.22), lineWidth: 0.75))
    }

    private func factualVerificationCard(checks: [RenewalAiFactualCheckItem], missingCount: Int) -> some View {
        let statusColor = missingCount == 0 ? palette.accentSuccess : palette.accentWarning
        let summaryText = missingCount == 0
            ? sf("renewal_ai.studio.factual_ok", Int64(checks.count))
            : sf("renewal_ai.studio.factual_missing", Int64(missingCount), Int64(checks.count))

        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 5) {
                Image(systemName: missingCount == 0 ? "checkmark.shield.fill" : "exclamationmark.triangle.fill")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(statusColor)
                Text(s("renewal_ai.studio.factual_title"))
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(palette.inkPrimary)
                Spacer()
                Text(summaryText)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(statusColor)
            }

            PlumeFlowLayout(horizontalSpacing: 5, verticalSpacing: 4) {
                ForEach(checks) { check in
                    HStack(spacing: 3) {
                        Image(systemName: check.preserved ? "checkmark" : "exclamationmark")
                            .font(.system(size: 8.5, weight: .bold))
                        Text("\(check.label): \(check.expectedValue)")
                            .font(.system(size: 10, design: .monospaced))
                    }
                    .foregroundStyle(check.preserved ? palette.accentSuccess : palette.accentWarning)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(check.preserved ? palette.accentSuccessSoft : palette.accentWarningSoft))
                }
            }
        }
        .padding(PlumeMetrics.space2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle.opacity(0.75)))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 0.75))
    }

    // MARK: - Footer Bar

    private var footerBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            if !canGenerate {
                HStack(spacing: 6) {
                    Image(systemName: "sparkles").font(.system(size: 11)).foregroundStyle(palette.accentAi)
                    Text(s("renewal_ai.studio.ai_disabled_banner"))
                        .font(.system(size: 10.5))
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)
                    Button(s("renewal_ai.drawer.open_ai_settings")) {
                        dismiss()
                        store.selectedSettingsTab = .ai
                        openSettings()
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                }
            }
            Spacer(minLength: PlumeMetrics.space2)
            Button { copyDraft() } label: {
                Label(
                    s(didCopyDraft ? "renewal_ai.studio.copied" : "renewal_ai.studio.copy"),
                    systemImage: didCopyDraft ? "checkmark" : "doc.on.doc"
                )
                .plumeFont(PlumeTypography.caption).fontWeight(.medium)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(draft == nil)

            Button { openInCompose() } label: {
                Label(s("renewal_ai.studio.open_compose"), systemImage: "paperplane.fill")
                    .plumeFont(PlumeTypography.caption).fontWeight(.semibold)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .disabled(draft == nil)
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.surfaceCard)
    }

    // MARK: - Actions & Live AI Execution

    private func triggerGenerate() {
        generationTask?.cancel()
        backTranslateTask?.cancel()
        errorMessage = nil

        let chosenLang = effectiveTargetLanguage
        let nativeLang = nativeLanguage

        if !isAiLive && isDemoActive {
            draft = RenewalAiStudioEngine.demoNegotiationDraft(
                item: item,
                intent: intent,
                tone: tone,
                targetLanguage: chosenLang,
                nativeLanguage: nativeLang,
                userNote: userNote
            )
            return
        }

        guard isAiLive else { return }
        let glossary = RenewalAiStudioEngine.activeGlossaryEntries(
            matching: [item.vendorName, item.planHint, item.sourceSubject, userNote],
            isDemo: isDemoActive,
            localeCode: localeCode
        )
        let prompt = RenewalAiStudioEngine.buildNegotiationPrompt(
            item: item,
            intent: intent,
            tone: tone,
            targetLanguage: chosenLang,
            userNote: userNote,
            glossaryEntries: glossary.entries
        )

        isGenerating = true
        generationTask = Task { @MainActor in
            defer { isGenerating = false }
            do {
                let anchorId = resolveAnchorMessageId()
                var generated: RenewalAiNegotiationDraft
                if let anchorId {
                    let res = try await store.client.aiDraftReply(
                        messageId: anchorId,
                        instruction: prompt,
                        outputLanguage: chosenLang.aiLanguageCode
                    )
                    guard !Task.isCancelled else { return }
                    generated = RenewalAiStudioEngine.parseNegotiationResponse(
                        rawBody: res.body,
                        rawSubject: res.subject,
                        item: item,
                        intent: intent,
                        tone: tone,
                        targetLanguage: chosenLang,
                        glossaryAppliedCount: glossary.entries.count
                    )
                } else {
                    let seed = RenewalAiStudioEngine.demoNegotiationDraft(
                        item: item,
                        intent: intent,
                        tone: tone,
                        targetLanguage: chosenLang,
                        nativeLanguage: nativeLang,
                        userNote: userNote
                    )
                    let tr = try await store.client.aiTranslateText(
                        subject: seed.subject,
                        body: seed.body,
                        targetLanguage: chosenLang.aiLanguageCode
                    )
                    guard !Task.isCancelled else { return }
                    generated = RenewalAiNegotiationDraft(
                        itemId: item.id,
                        intent: intent,
                        tone: tone,
                        targetLanguage: chosenLang,
                        subject: tr.translatedSubject.isEmpty ? seed.subject : tr.translatedSubject,
                        body: tr.translatedBody.isEmpty ? seed.body : tr.translatedBody,
                        backTranslationSubject: "",
                        backTranslationBody: "",
                        glossaryAppliedCount: glossary.entries.count,
                        isDemoFallback: false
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

    private func refreshBackTranslation(for currentDraft: RenewalAiNegotiationDraft) {
        backTranslateTask?.cancel()
        if currentDraft.targetLanguage == nativeLanguage {
            draft?.backTranslationSubject = currentDraft.subject
            draft?.backTranslationBody = currentDraft.body
            return
        }
        guard isAiLive else { return }
        isBackTranslating = true
        backTranslateTask = Task { @MainActor in
            defer { isBackTranslating = false }
            if let tr = try? await store.client.aiTranslateText(
                subject: currentDraft.subject,
                body: currentDraft.body,
                targetLanguage: nativeLanguage.aiLanguageCode
            ) {
                guard !Task.isCancelled else { return }
                draft?.backTranslationSubject = tr.translatedSubject
                draft?.backTranslationBody = tr.translatedBody
            }
        }
    }

    private func resolveAnchorMessageId() -> String? {
        if !item.isDemoItem, store.messages.contains(where: { $0.id == item.sourceMessageId }) {
            return item.sourceMessageId
        }
        return store.messages.first?.id
    }

    private func copyDraft() {
        guard let activeDraft = draft else { return }
        let text = "\(activeDraft.subject)\n\n\(activeDraft.body)"
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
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
        store.composeState.to = item.sourceSender
        store.composeState.subject = activeDraft.subject
        store.composeState.body = activeDraft.body
        store.composeState.suggestedTranslateLanguage = activeDraft.targetLanguage.translationTargetLanguage
        openWindow(id: "compose")
        dismiss()
    }

    private func pill(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .font(.system(size: 10.5, weight: .medium))
            .foregroundStyle(fg)
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(Capsule().fill(bg))
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
    }
}
