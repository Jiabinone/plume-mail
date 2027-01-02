import AppKit
import PlumeAppCore
import PlumeModels
import PlumeTriageKit
import SwiftUI

package enum TempMailAiShieldTab: String, CaseIterable, Identifiable, Sendable {
    case audit
    case outreach

    package var id: String { rawValue }

    package func localizedTitle(localeCode: String) -> String {
        TempMailAiDecoderL10n.string("tempmail_ai.shield.tab.\(rawValue)", localeCode: localeCode)
    }
}

package struct TempMailAiShieldSheetView: View {
    @Bindable package var store: AppStore
    package let alias: TempAlias
    package let messages: [TempMessage]
    @Bindable package var aiState: TempMailAiViewState

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openWindow) private var openWindow
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var activeTab: TempMailAiShieldTab = .audit
    @State private var isAuditing: Bool = false
    @State private var isBurning: Bool = false
    @State private var selectedGoal: TempMailOutreachGoal = .cancelTrial
    @State private var outreachLanguage: TranslationTargetLanguage
    @State private var customNote: String = ""
    @State private var editedRecipient: String = ""
    @State private var editedSubject: String = ""
    @State private var editedBody: String = ""
    @State private var currentDraft: TempMailOutreachDraft? = nil
    @State private var isDrafting: Bool = false
    @State private var burnAfterCompose: Bool = false
    @State private var localToast: String? = nil
    @State private var draftTask: Task<Void, Never>? = nil

    package init(
        store: AppStore,
        alias: TempAlias,
        messages: [TempMessage],
        aiState: TempMailAiViewState
    ) {
        self.store = store
        self.alias = alias
        self.messages = messages
        self.aiState = aiState
        let detected = TempMailAiDecoderEngine.detectedVendorLanguage(from: messages)
        _outreachLanguage = State(initialValue: detected)
    }

    private var localeCode: String { store.effectiveLocaleCode }
    private var isDemo: Bool { store.isDemoMode || store.launchDemoMode }
    private var uiLanguage: TranslationTargetLanguage {
        TempMailAiDecoderEngine.defaultTargetLanguage(for: localeCode)
    }
    private var auditResult: TempMailAliasAuditResult? {
        aiState.aliasAudits[alias.id]
    }

    private func l(_ key: String) -> String {
        TempMailAiDecoderL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        String(format: l(key), locale: Locale(identifier: localeCode), arguments: args)
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            tabBar
            Rectangle().fill(palette.borderSubtle).frame(height: 1)

            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    if activeTab == .audit {
                        auditTabContent
                    } else {
                        outreachTabContent
                    }
                }
                .padding(PlumeMetrics.space4)
            }
            .background(palette.canvasDetail)

            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            footerBar
        }
        .frame(width: 740, height: 540)
        .background(palette.canvasDetail)
        .task {
            await runAliasAudit(forceRefresh: false)
            triggerOutreachGeneration(forceRefresh: false)
        }
        .onDisappear {
            draftTask?.cancel()
        }
    }

    // MARK: - Header & Tabs

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .fill(palette.accentAiSoft)
                Image(systemName: "shield.lefthalf.filled.badge.checkmark")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                Text(l("tempmail_ai.shield.title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                Text(lf("tempmail_ai.shield.subtitle", alias.address, Int64(messages.count)))
                    .font(.system(size: 11.5, weight: .regular, design: .monospaced))
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer()

            PlumeIconButton(
                systemImage: "xmark",
                size: 26,
                iconSize: 11,
                helpText: l("tempmail_ai.shield.close"),
                accessibilityLabelText: l("tempmail_ai.shield.close")
            ) {
                dismiss()
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.surfaceCard)
    }

    private var tabBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            ForEach(TempMailAiShieldTab.allCases) { tab in
                let selected = activeTab == tab
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        activeTab = tab
                    }
                } label: {
                    Text(tab.localizedTitle(localeCode: localeCode))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(selected ? .semibold : .medium)
                        .foregroundStyle(selected ? palette.accentAi : palette.inkSecondary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(selected ? palette.accentAiSoft : Color.clear))
                        .overlay(
                            Capsule().strokeBorder(
                                selected ? palette.accentAi.opacity(0.28) : Color.clear,
                                lineWidth: 1
                            )
                        )
                }
                .buttonStyle(PlumePressButtonStyle())
                .focusEffectDisabled()
            }
            Spacer()
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2)
        .background(palette.surfaceCard)
    }

    // MARK: - Tab 1: Privacy Shield & Lifecycle

    @ViewBuilder
    private var auditTabContent: some View {
        let audit = auditResult ?? TempMailAiDecoderEngine.auditAliasHeuristically(
            alias: alias,
            messages: messages,
            targetLanguage: uiLanguage
        )

        if messages.isEmpty {
            HStack(spacing: 8) {
                Image(systemName: "info.circle.fill")
                    .font(.system(size: 11.5))
                    .foregroundStyle(palette.accentPrimary)
                Text(l("tempmail_ai.shield.no_messages_note"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkPrimary)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentPrimarySoft))
        }

        PlumeGlassCard(cornerRadius: PlumeMetrics.radiusMd, elevation: .card) {
            HStack(spacing: PlumeMetrics.space4) {
                trustRing(score: audit.trustScore)

                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        aliasVerdictPill(audit.verdict)
                        Spacer()
                        PlumeSubtlePillButton(
                            title: l("tempmail_ai.shield.refresh_audit"),
                            systemImage: "arrow.clockwise",
                            isLoading: isAuditing
                        ) {
                            Task { await runAliasAudit(forceRefresh: true) }
                        }
                    }

                    Text(audit.executiveBrief)
                        .plumeFont(PlumeTypography.callout)
                        .foregroundStyle(palette.inkPrimary)
                        .textSelection(.enabled)

                    HStack(spacing: 6) {
                        Text(l("tempmail_ai.shield.replacement_note_label") + ":")
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                        Text(audit.recommendedReplacementNote)
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.inkPrimary)
                    }
                }
            }
        }

        // Vendor leakage radar
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            elevation: .flat,
            accentBarColor: audit.leakSuspected ? palette.accentDanger : palette.accentSuccess
        ) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Image(systemName: audit.leakSuspected ? "exclamationmark.triangle.fill" : "checkmark.shield.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(audit.leakSuspected ? palette.accentDanger : palette.accentSuccess)
                    Text(l("tempmail_ai.shield.leak_title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                }

                Text(l(audit.leakSuspected ? "tempmail_ai.shield.leak_detected" : "tempmail_ai.shield.leak_clean"))
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkSecondary)

                if !audit.leakedDomains.isEmpty {
                    PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                        ForEach(audit.leakedDomains, id: \.self) { domain in
                            Text(domain)
                                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                .foregroundStyle(palette.accentDanger)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Capsule().fill(palette.accentDangerSoft))
                        }
                    }
                }
            }
        }

        // Aggregated findings
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            Text(l("tempmail_ai.shield.findings_title"))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkSecondary)

            if audit.keySignals.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(palette.accentSuccess)
                    Text(l("tempmail_ai.shield.findings_empty"))
                        .plumeFont(PlumeTypography.callout)
                        .foregroundStyle(palette.inkSecondary)
                }
                .padding(PlumeMetrics.space3)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
            } else {
                ForEach(audit.keySignals) { sig in
                    findingRow(sig)
                }
            }
        }
    }

    // MARK: - Tab 2: Cross-Language Opt-Out / Delete Studio

    @ViewBuilder
    private var outreachTabContent: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack {
                Text(l("tempmail_ai.outreach.goal_label"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkSecondary)
                Spacer()
                outreachLanguageMenu
            }

            PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                ForEach(TempMailOutreachGoal.allCases) { goal in
                    let selected = selectedGoal == goal
                    Button {
                        guard selectedGoal != goal else { return }
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                            selectedGoal = goal
                        }
                        triggerOutreachGeneration(forceRefresh: false)
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: goal.systemImage)
                                .font(.system(size: 10.5, weight: .semibold))
                            Text(goal.localizedTitle(localeCode: localeCode))
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(selected ? .semibold : .medium)
                        }
                        .foregroundStyle(selected ? palette.accentAi : palette.inkSecondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(selected ? palette.accentAiSoft : palette.surfaceCard))
                        .overlay(
                            Capsule().strokeBorder(
                                selected ? palette.accentAi.opacity(0.32) : palette.borderSubtle,
                                lineWidth: 1
                            )
                        )
                    }
                    .buttonStyle(PlumePressButtonStyle())
                    .focusEffectDisabled()
                }
            }

            HStack(spacing: PlumeMetrics.space2) {
                TextField(l("tempmail_ai.outreach.note_placeholder"), text: $customNote)
                    .textFieldStyle(.plain)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkPrimary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                    .onSubmit { triggerOutreachGeneration(forceRefresh: true) }

                PlumeSubtlePillButton(
                    title: l("tempmail_ai.outreach.generate"),
                    systemImage: "sparkles",
                    isLoading: isDrafting
                ) {
                    triggerOutreachGeneration(forceRefresh: true)
                }
            }
        }

        // Editable draft card
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: 8) {
                Text(l("tempmail_ai.outreach.recipient"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .frame(width: 56, alignment: .leading)
                TextField("", text: $editedRecipient)
                    .textFieldStyle(.plain)
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkPrimary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))

            HStack(spacing: 8) {
                Text(l("tempmail_ai.outreach.subject"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .frame(width: 56, alignment: .leading)
                TextField("", text: $editedSubject)
                    .textFieldStyle(.plain)
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkPrimary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))

            TextEditor(text: $editedBody)
                .font(.system(size: 12.5))
                .foregroundStyle(palette.inkPrimary)
                .scrollContentBackground(.hidden)
                .padding(8)
                .frame(minHeight: 130)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
        }

        // Fact-Guard & Back-Translation
        let warnings = TempMailAiDecoderEngine.verifyOutreachFactGuard(
            alias: alias,
            body: editedBody,
            messages: messages
        )
        HStack(spacing: 6) {
            Image(systemName: warnings.isEmpty ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                .font(.system(size: 11))
                .foregroundStyle(warnings.isEmpty ? palette.accentSuccess : palette.accentWarning)
            Text(
                warnings.isEmpty
                    ? l("tempmail_ai.outreach.fact_guard_ok")
                    : lf("tempmail_ai.outreach.fact_guard_warn", warnings.joined(separator: ", "))
            )
            .plumeFont(PlumeTypography.caption)
            .foregroundStyle(warnings.isEmpty ? palette.accentSuccess : palette.accentWarning)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .fill(warnings.isEmpty ? palette.accentSuccessSoft : palette.accentWarningSoft)
        )

        if let backText = currentDraft?.backTranslation, !backText.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                Text(lf("tempmail_ai.outreach.back_translation", uiLanguage.nativeName))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkSecondary)
                Text(backText)
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkSecondary)
                    .textSelection(.enabled)
            }
            .padding(PlumeMetrics.space3)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
        }
    }

    // MARK: - Footer

    private var footerBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            if activeTab == .outreach {
                Toggle(isOn: $burnAfterCompose) {
                    Text(l("tempmail_ai.outreach.burn_after_compose"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                }
                .toggleStyle(.checkbox)
            } else if let localToast {
                Text(localToast)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.accentSuccess)
            }

            Spacer()

            if activeTab == .outreach, let localToast {
                Text(localToast)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.accentSuccess)
            }

            if activeTab == .audit {
                PlumeSubtlePillButton(
                    title: l("tempmail_ai.shield.copy_brief"),
                    systemImage: "doc.on.doc"
                ) {
                    let brief = (auditResult ?? TempMailAiDecoderEngine.auditAliasHeuristically(
                        alias: alias,
                        messages: messages,
                        targetLanguage: uiLanguage
                    )).executiveBrief
                    copyToClipboard(brief)
                }

                PlumeSubtlePillButton(
                    title: isBurning ? l("tempmail_ai.shield.burning") : l("tempmail_ai.shield.burn_replace"),
                    systemImage: "flame.fill",
                    prominentTint: palette.accentDanger,
                    isLoading: isBurning
                ) {
                    Task { await burnAndReplace() }
                }
            } else {
                PlumeSubtlePillButton(
                    title: l("tempmail_ai.outreach.copy_draft"),
                    systemImage: "doc.on.doc",
                    isDisabled: editedBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ) {
                    copyToClipboard("\(editedSubject)\n\n\(editedBody)")
                }

                PlumeSubtlePillButton(
                    title: l("tempmail_ai.outreach.open_compose"),
                    systemImage: "paperplane.fill",
                    prominentTint: palette.accentPrimary,
                    isDisabled: editedBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ) {
                    openDraftInCompose()
                }
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.surfaceCard)
    }

    // MARK: - Subviews

    private var outreachLanguageMenu: some View {
        Menu {
            ForEach(TranslationTargetLanguage.allCases) { lang in
                Button {
                    outreachLanguage = lang
                    triggerOutreachGeneration(forceRefresh: false)
                } label: {
                    HStack {
                        Text(lang.nativeName)
                        if lang == outreachLanguage { Image(systemName: "checkmark") }
                    }
                }
            }
        } label: {
            HStack(spacing: 5) {
                Text(l("tempmail_ai.outreach.lang_label") + ":")
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                Text(outreachLanguage.nativeName)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.accentPrimary)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Capsule().fill(palette.surfaceCard))
            .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
    }

    private func trustRing(score: Int) -> some View {
        let tint: Color = score >= 75 ? palette.accentSuccess : (score >= 50 ? palette.accentWarning : palette.accentDanger)
        return VStack(spacing: 3) {
            ZStack {
                Circle()
                    .stroke(palette.borderSubtle, lineWidth: 5)
                    .frame(width: 56, height: 56)
                Circle()
                    .trim(from: 0, to: CGFloat(score) / 100.0)
                    .stroke(tint, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .frame(width: 56, height: 56)
                    .rotationEffect(.degrees(-90))
                Text("\(score)")
                    .font(.system(size: 16, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(palette.inkPrimary)
            }
            Text(l("tempmail_ai.shield.trust_label"))
                .plumeFont(PlumeTypography.keycap)
                .foregroundStyle(palette.inkSecondary)
        }
        .frame(width: 84)
    }

    private func aliasVerdictPill(_ verdict: TempMailAliasVerdict) -> some View {
        let tint: Color = switch verdict {
        case .keep: palette.accentSuccess
        case .extend: palette.accentPrimary
        case .burnAndReplace: palette.accentDanger
        }
        let bg: Color = switch verdict {
        case .keep: palette.accentSuccessSoft
        case .extend: palette.accentPrimarySoft
        case .burnAndReplace: palette.accentDangerSoft
        }
        return HStack(spacing: 5) {
            Image(systemName: verdict.systemImage)
                .font(.system(size: 11, weight: .semibold))
            Text(verdict.localizedTitle(localeCode: localeCode))
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.semibold)
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(Capsule().fill(bg))
    }

    private func findingRow(_ sig: TempMailRiskSignal) -> some View {
        let tint = sig.severity == .high ? palette.accentDanger : (sig.severity == .medium ? palette.accentWarning : palette.accentPrimary)
        let bg = sig.severity == .high ? palette.accentDangerSoft : (sig.severity == .medium ? palette.accentWarningSoft : palette.accentPrimarySoft)
        return VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Text(sig.severity.localizedTitle(localeCode: localeCode).uppercased())
                    .plumeFont(PlumeTypography.keycap)
                    .foregroundStyle(tint)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(bg))
                Text(sig.title)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
            }
            Text(sig.explanation)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
        }
        .padding(PlumeMetrics.space2 + 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Actions

    private func runAliasAudit(forceRefresh: Bool) async {
        guard !isAuditing else { return }
        isAuditing = true
        defer { isAuditing = false }
        await aiState.auditAlias(
            alias,
            messages: messages,
            store: store,
            isDemo: isDemo,
            forceRefresh: forceRefresh
        )
    }

    private func triggerOutreachGeneration(forceRefresh: Bool) {
        draftTask?.cancel()
        draftTask = Task {
            isDrafting = true
            defer { isDrafting = false }
            let draft = await aiState.generateOutreachDraft(
                alias: alias,
                messages: messages,
                goal: selectedGoal,
                targetLanguage: outreachLanguage,
                customNote: customNote,
                store: store,
                isDemo: isDemo,
                forceRefresh: forceRefresh
            )
            guard !Task.isCancelled else { return }
            currentDraft = draft
            editedRecipient = draft.recipientAddress
            editedSubject = draft.subject
            editedBody = draft.body
        }
    }

    private func burnAndReplace() async {
        guard !isBurning else { return }
        isBurning = true
        defer { isBurning = false }
        let note = auditResult?.recommendedReplacementNote
            ?? TempMailAiDecoderEngine.auditAliasHeuristically(
                alias: alias,
                messages: messages,
                targetLanguage: uiLanguage
            ).recommendedReplacementNote
        await aiState.burnAndReplaceAlias(
            alias,
            replacementNote: note,
            store: store,
            isDemo: isDemo
        )
        store.showActionToast(l("tempmail_ai.shield.toast_burned"))
        dismiss()
    }

    private func openDraftInCompose() {
        let accountId = store.preferredAccountId
        let bodyWithSignature = ComposeSignatureHelper.applyInitialSignature(
            body: editedBody,
            signature: store.signatureForAccount(id: accountId)
        )
        store.composeState = ComposeDraftState(
            accountId: accountId,
            to: editedRecipient.trimmingCharacters(in: .whitespacesAndNewlines),
            cc: "",
            bcc: "",
            subject: editedSubject,
            body: bodyWithSignature,
            suggestedTranslateLanguage: outreachLanguage
        )
        store.lastComposeError = nil
        openWindow(id: "compose")

        if burnAfterCompose {
            Task {
                await aiState.deleteAliasRespectingDemo(alias.id, store: store, isDemo: isDemo)
            }
        }
        dismiss()
    }

    private func copyToClipboard(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(trimmed, forType: .string)
        localToast = l("tempmail_ai.shield.toast_copied")
    }
}
