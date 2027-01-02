#if canImport(AppKit)
import AppKit
#endif
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumePrivacyKit
import SwiftUI

/// 780×580 Bilingual DSAR & Account-Deletion Studio for drafting formal cross-language
/// privacy requests, verifying back-translations, guarding identity facts, and launching Compose.
struct ServiceFootprintAiDsarSheetView: View {
    @Bindable var store: AppStore
    let record: ServiceAccountRecord
    let assessment: ServiceFootprintAiServiceAssessment?
    let anchorMessageId: String?
    let onCopiedFeedback: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @Environment(\.openWindow) private var openWindow
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var requestKind: FootprintDsarRequestKind
    @State private var jurisdiction: FootprintJurisdiction
    @State private var targetLanguage: TranslationTargetLanguage
    @State private var registeredAlias: String
    @State private var recipientEmail: String
    @State private var customNote: String = ""
    @State private var draftSubject: String = ""
    @State private var draftBody: String = ""
    @State private var backTranslationSubject: String = ""
    @State private var backTranslationBody: String = ""
    @State private var isDemoDraft: Bool = false
    @State private var isGenerating: Bool = false
    @State private var isTranslatingBack: Bool = false
    @State private var errorMessage: String? = nil
    @State private var copiedLetter: Bool = false
    @State private var copyResetTask: Task<Void, Never>? = nil

    private var localeCode: String { store.effectiveLocaleCode }
    private var uiTargetLanguage: TranslationTargetLanguage {
        ServiceFootprintAiEngine.targetLanguage(for: localeCode)
    }
    private var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }
    private var isAiLive: Bool { store.settings.ai.enabled }

    private var availableAliases: [String] {
        var list = record.aliasesUsed
        if list.isEmpty, let primary = store.accounts.first?.email.address, !primary.isEmpty {
            list = [primary]
        }
        return list
    }

    private var resolvedJurisdiction: FootprintJurisdiction {
        jurisdiction == .auto ? ServiceFootprintAiEngine.inferredJurisdiction(for: record.serviceDomain) : jurisdiction
    }

    private var factCheck: (verified: [String], missing: [String]) {
        ServiceFootprintAiEngine.verifyIdentityFacts(
            subject: draftSubject,
            body: draftBody,
            registeredAlias: registeredAlias,
            serviceDomain: record.serviceDomain
        )
    }

    private func l(_ key: String) -> String {
        ServiceFootprintAiL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        ServiceFootprintAiL10n.formatArgs(key, localeCode: localeCode, arguments: args)
    }

    init(
        store: AppStore,
        record: ServiceAccountRecord,
        assessment: ServiceFootprintAiServiceAssessment?,
        anchorMessageId: String?,
        onCopiedFeedback: @escaping (String) -> Void
    ) {
        self.store = store
        self.record = record
        self.assessment = assessment
        self.anchorMessageId = anchorMessageId
        self.onCopiedFeedback = onCopiedFeedback

        let initialKind: FootprintDsarRequestKind = switch record.migrationStatus {
        case .migrate: .aliasMigration
        case .close: .erasureDeletion
        default:
            assessment?.recommendedStatus == .migrate ? .aliasMigration : .erasureDeletion
        }
        let initialJur: FootprintJurisdiction = assessment?.jurisdiction ?? .auto
        let initialLang = ServiceFootprintAiEngine.suggestedVendorLanguage(for: record.serviceDomain)
        let initialAlias = record.aliasesUsed.first
            ?? store.accounts.first?.email.address
            ?? ServiceFootprintAiL10n.string("footprint_ai.dsar.unknown_alias", localeCode: store.effectiveLocaleCode)
        let initialRecipient = ServiceFootprintAiEngine.suggestedRecipientEmail(
            for: record.serviceDomain,
            assessment: assessment
        )

        self._requestKind = State(initialValue: initialKind)
        self._jurisdiction = State(initialValue: initialJur)
        self._targetLanguage = State(initialValue: initialLang)
        self._registeredAlias = State(initialValue: initialAlias)
        self._recipientEmail = State(initialValue: initialRecipient)
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            hairlineDivider
            configurationStrip
            hairlineDivider
            workspaceBody.frame(maxWidth: .infinity, maxHeight: .infinity)
            hairlineDivider
            footerBar
        }
        .frame(width: 780, height: 580)
        .background(palette.canvasDetail)
        .onExitCommand { dismiss() }
        .task(id: record.serviceDomain) {
            await generateDsarDraft()
        }
        .onDisappear {
            copyResetTask?.cancel()
            copyResetTask = nil
        }
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "doc.text.magnifyingglass")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(l("footprint_ai.dsar.title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)

                    if isAiLive {
                        badgePill(l("footprint_ai.card.badge_live"), fg: palette.accentAi, bg: palette.accentAiSoft)
                    } else if isDemoActive || isDemoDraft {
                        badgePill(l("footprint_ai.card.badge_demo"), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                    } else {
                        badgePill(l("footprint_ai.card.badge_ai_off"), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
                    }
                }

                Text(lf("footprint_ai.dsar.subtitle", record.displayName, record.serviceDomain))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            Button { dismiss() } label: {
                Text(l("footprint_ai.dsar.close"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(palette.surfaceCard)
                            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                    )
            }
            .buttonStyle(PlumePressButtonStyle())
            .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasDetail)
    }

    // MARK: - Configuration Strip

    private var configurationStrip: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                ForEach(FootprintDsarRequestKind.allCases) { kind in
                    let isSelected = requestKind == kind
                    Button {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                            requestKind = kind
                        }
                        Task { await generateDsarDraft() }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: kind.systemImage).font(.system(size: 10.5, weight: .semibold))
                            Text(kind.localizedTitle(localeCode: localeCode))
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(isSelected ? .semibold : .medium)
                        }
                        .foregroundStyle(isSelected ? palette.accentAi : palette.inkSecondary)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4.5)
                        .background(
                            Capsule().fill(isSelected ? palette.accentAiSoft : palette.surfaceCard)
                                .overlay(
                                    Capsule().strokeBorder(
                                        isSelected ? palette.accentAi.opacity(0.38) : palette.borderSubtle,
                                        lineWidth: 1
                                    )
                                )
                        )
                    }
                    .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
                    .fixedSize(horizontal: true, vertical: false)
                    .help(kind.localizedSubtitle(localeCode: localeCode))
                }

                Spacer(minLength: 4)

                Button {
                    Task { await generateDsarDraft() }
                } label: {
                    Label(
                        l(draftBody.isEmpty ? "footprint_ai.dsar.generate" : "footprint_ai.dsar.regenerate"),
                        systemImage: "sparkles"
                    )
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .disabled(isGenerating)
                .fixedSize(horizontal: true, vertical: false)
            }

            HStack(spacing: 10) {
                pickerField(title: l("footprint_ai.dsar.jurisdiction_label")) {
                    Picker("", selection: $jurisdiction) {
                        ForEach(FootprintJurisdiction.allCases) { jur in
                            Text(jur.localizedTitle(localeCode: localeCode)).tag(jur)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .onChange(of: jurisdiction) { _, _ in
                        Task { await generateDsarDraft() }
                    }
                }

                pickerField(title: l("footprint_ai.dsar.language_label")) {
                    Picker("", selection: $targetLanguage) {
                        ForEach(TranslationTargetLanguage.allCases) { lang in
                            Text(lang.nativeName).tag(lang)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .onChange(of: targetLanguage) { _, _ in
                        Task { await generateDsarDraft() }
                    }
                }

                if availableAliases.count > 1 {
                    pickerField(title: l("footprint_ai.dsar.alias_label")) {
                        Picker("", selection: $registeredAlias) {
                            ForEach(availableAliases, id: \.self) { alias in
                                Text(alias).tag(alias)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .onChange(of: registeredAlias) { _, _ in
                            Task { await generateDsarDraft() }
                        }
                    }
                } else {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(l("footprint_ai.dsar.alias_label"))
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkTertiary)
                        Text(registeredAlias)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkPrimary)
                            .lineLimit(1)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(
                                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                    .fill(palette.surfaceCard)
                                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                            )
                    }
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(l("footprint_ai.dsar.recipient_label"))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                    TextField(l("footprint_ai.dsar.recipient_placeholder"), text: $recipientEmail)
                        .textFieldStyle(.plain)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkPrimary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                .fill(palette.surfaceCard)
                                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                        )
                }
            }

            HStack(spacing: 8) {
                TextField(l("footprint_ai.dsar.note_placeholder"), text: $customNote)
                    .textFieldStyle(.plain)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkPrimary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4.5)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(palette.surfaceCard)
                            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                    )

                badgePill(
                    resolvedJurisdiction.statutoryCitation(localeCode: localeCode),
                    fg: palette.inkSecondary,
                    bg: palette.surfaceSubtle
                )
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, 10)
        .background(palette.canvasList)
    }

    // MARK: - Side-by-Side Workspace

    @ViewBuilder
    private var workspaceBody: some View {
        VStack(spacing: 8) {
            if !isAiLive && !isDemoActive {
                HStack(spacing: 8) {
                    Image(systemName: "info.circle.fill")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(palette.accentAi)
                    Text(l("footprint_ai.dsar.ai_off_banner"))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)
                    Spacer()
                    Button(l("footprint_ai.card.open_settings")) {
                        store.selectedSettingsTab = .ai
                        dismiss()
                        openSettings()
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    .fixedSize(horizontal: true, vertical: false)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft.opacity(0.65)))
            } else if let errorMessage {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(palette.accentDanger)
                    Text(errorMessage)
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.accentDanger)
                        .lineLimit(1)
                    Spacer()
                    Button(l("footprint_ai.card.retry")) {
                        Task { await generateDsarDraft() }
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentDangerSoft))
            }

            if isGenerating {
                VStack(spacing: 10) {
                    Spacer()
                    ProgressView().controlSize(.regular)
                    Text(l("footprint_ai.dsar.generating"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                HStack(spacing: 12) {
                    leftLetterPane
                    rightBackTranslationPane
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, 10)
    }

    private var leftLetterPane: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text(lf("footprint_ai.dsar.left_pane_title", targetLanguage.nativeName))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkSecondary)
                Spacer()
                identityFactGuardPill
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(l("footprint_ai.dsar.subject_label"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                TextField("", text: $draftSubject)
                    .textFieldStyle(.plain)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary)
                    .padding(7)
                    .background(cardFieldBox(fill: palette.surfaceCard))
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(l("footprint_ai.dsar.body_label"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                TextEditor(text: $draftBody)
                    .font(PlumeTypography.callout.font)
                    .foregroundStyle(palette.inkPrimary)
                    .scrollContentBackground(.hidden)
                    .padding(6)
                    .background(cardFieldBox(fill: palette.surfaceCard))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var rightBackTranslationPane: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text(lf("footprint_ai.dsar.right_pane_title", uiTargetLanguage.nativeName))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkSecondary)
                Spacer()
                Button {
                    Task { await verifyBackTranslation() }
                } label: {
                    Label(
                        isTranslatingBack ? l("footprint_ai.dsar.verifying") : l("footprint_ai.dsar.verify_back_translation"),
                        systemImage: "arrow.triangle.2.circlepath"
                    )
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .disabled(isTranslatingBack || draftBody.isEmpty)
                .fixedSize(horizontal: true, vertical: false)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(l("footprint_ai.dsar.subject_label"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                Text(backTranslationSubject.isEmpty ? "—" : backTranslationSubject)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkPrimary)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(7)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(l("footprint_ai.dsar.body_label"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                ScrollView {
                    Text(backTranslationBody.isEmpty ? l("footprint_ai.dsar.back_translation_unavailable") : backTranslationBody)
                        .plumeFont(PlumeTypography.callout)
                        .foregroundStyle(backTranslationBody.isEmpty ? palette.inkTertiary : palette.inkPrimary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(8)
                }
                .background(cardFieldBox(fill: palette.surfaceSubtle))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private var identityFactGuardPill: some View {
        let check = factCheck
        if check.missing.isEmpty {
            HStack(spacing: 4) {
                Image(systemName: "checkmark.shield.fill").font(.system(size: 10, weight: .semibold))
                Text(lf("footprint_ai.dsar.fact_verified", check.verified.joined(separator: " · ")))
                    .lineLimit(1)
            }
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(palette.accentSuccess)
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(Capsule().fill(palette.accentSuccessSoft))
        } else {
            HStack(spacing: 5) {
                Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 10, weight: .semibold))
                Text(lf("footprint_ai.dsar.fact_missing", check.missing.joined(separator: ", ")))
                    .lineLimit(1)
                Button(l("footprint_ai.dsar.fact_insert")) {
                    let addendum = "\n\n[\(record.serviceDomain) / \(registeredAlias)]"
                    draftBody = draftBody.trimmingCharacters(in: .whitespacesAndNewlines) + addendum
                }
                .buttonStyle(.plain)
                .underline()
            }
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(palette.accentWarning)
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(Capsule().fill(palette.accentWarningSoft))
        }
    }

    // MARK: - Footer

    private var footerBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "lock.shield")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(palette.inkTertiary)
            Text(l("footprint_ai.dsar.footer_safety"))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(1)

            Spacer(minLength: 8)

            Button {
                copyFormalLetter()
            } label: {
                Label(
                    copiedLetter ? l("footprint.row.copied_alias") : l("footprint_ai.dsar.copy_letter"),
                    systemImage: copiedLetter ? "checkmark" : "doc.on.doc"
                )
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(draftBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

            Button {
                openInCompose()
            } label: {
                Label(l("footprint_ai.dsar.open_compose"), systemImage: "square.and.pencil")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .disabled(draftBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, 10)
        .background(palette.canvasList)
    }

    // MARK: - Actions

    private func generateDsarDraft() async {
        guard !isGenerating else { return }
        isGenerating = true
        errorMessage = nil
        defer { isGenerating = false }

        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
        let glossaryEntries = TranslationGlossaryStore.shared.enabledEntries

        if isAiLive, let anchorId = resolveAnchorMessageId() {
            do {
                let prompt = ServiceFootprintAiEngine.buildDsarPrompt(
                    record: record,
                    registeredAlias: registeredAlias,
                    recipientEmail: recipientEmail,
                    requestKind: requestKind,
                    jurisdiction: resolvedJurisdiction,
                    targetLanguage: targetLanguage,
                    uiLocaleCode: localeCode,
                    customNote: customNote,
                    glossaryEntries: glossaryEntries
                )
                let res = try await store.client.aiDraftReply(
                    messageId: anchorId,
                    instruction: prompt,
                    outputLanguage: targetLanguage.aiLanguageCode
                )
                let parsed = ServiceFootprintAiEngine.parseDsarResponse(
                    rawText: res.body,
                    record: record,
                    registeredAlias: registeredAlias,
                    recipientEmail: recipientEmail,
                    requestKind: requestKind,
                    jurisdiction: resolvedJurisdiction,
                    targetLanguage: targetLanguage
                )
                draftSubject = parsed.subject
                draftBody = parsed.body
                if !parsed.recipientEmail.isEmpty {
                    recipientEmail = parsed.recipientEmail
                }
                isDemoDraft = false
                await verifyBackTranslation()
                return
            } catch {
                if !isDemoActive {
                    errorMessage = error.localizedDescription
                }
            }
        }

        let fallback = ServiceFootprintAiEngine.demoDsarDraft(
            record: record,
            registeredAlias: registeredAlias,
            recipientEmail: recipientEmail,
            requestKind: requestKind,
            jurisdiction: resolvedJurisdiction,
            targetLanguage: targetLanguage,
            uiLocaleCode: localeCode,
            isDemo: isDemoActive
        )
        draftSubject = fallback.subject
        draftBody = fallback.body
        backTranslationSubject = fallback.backTranslationSubject
        backTranslationBody = fallback.backTranslationBody
        isDemoDraft = fallback.isDemo
    }

    private func verifyBackTranslation() async {
        let subj = draftSubject.trimmingCharacters(in: .whitespacesAndNewlines)
        let body = draftBody.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty else { return }

        if targetLanguage == uiTargetLanguage {
            backTranslationSubject = subj
            backTranslationBody = body
            return
        }

        if isAiLive {
            isTranslatingBack = true
            defer { isTranslatingBack = false }
            do {
                let res = try await store.client.aiTranslateText(
                    subject: subj,
                    body: body,
                    targetLanguage: uiTargetLanguage.aiLanguageCode
                )
                backTranslationSubject = res.translatedSubject
                backTranslationBody = res.translatedBody
                return
            } catch {
                if !isDemoActive {
                    errorMessage = error.localizedDescription
                    return
                }
            }
        }

        let demo = ServiceFootprintAiEngine.demoDsarDraft(
            record: record,
            registeredAlias: registeredAlias,
            recipientEmail: recipientEmail,
            requestKind: requestKind,
            jurisdiction: resolvedJurisdiction,
            targetLanguage: targetLanguage,
            uiLocaleCode: localeCode,
            isDemo: isDemoActive
        )
        backTranslationSubject = demo.backTranslationSubject
        backTranslationBody = demo.backTranslationBody
    }

    private func resolveAnchorMessageId() -> String? {
        if let anchorMessageId, store.messages.contains(where: { $0.id == anchorMessageId }) {
            return anchorMessageId
        }
        if store.messages.contains(where: { $0.id == record.latestMessageId }) {
            return record.latestMessageId
        }
        return store.messages.first?.id
    }

    private func copyFormalLetter() {
        let combined = """
        To: \(recipientEmail)
        Subject: \(draftSubject)

        \(draftBody)
        """
        #if canImport(AppKit)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(combined, forType: .string)
        #endif
        copiedLetter = true
        onCopiedFeedback(lf("footprint_ai.feedback.dsar_copied", record.displayName))
        copyResetTask?.cancel()
        copyResetTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(2.2))
            guard !Task.isCancelled else { return }
            copiedLetter = false
        }
    }

    private func openInCompose() {
        store.prepareNewCompose()
        if let matchedAccount = record.accountIds.first(where: { id in
            store.accounts.contains(where: { $0.id == id })
        }) {
            store.composeState.accountId = matchedAccount
        }
        store.composeState.to = recipientEmail.trimmingCharacters(in: .whitespacesAndNewlines)
        store.composeState.subject = draftSubject
        store.composeState.body = draftBody + (store.composeState.body.isEmpty ? "" : "\n\n" + store.composeState.body)
        store.composeState.suggestedTranslateLanguage = targetLanguage
        dismiss()
        openWindow(id: "compose")
    }

    // MARK: - Helpers

    private var hairlineDivider: some View {
        Rectangle().fill(palette.borderSubtle).frame(height: 1)
    }

    private func pickerField<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)
            content()
                .controlSize(.small)
        }
    }

    private func cardFieldBox(fill: Color) -> some View {
        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
            .fill(fill)
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func badgePill(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .lineLimit(1)
            .foregroundStyle(fg)
            .padding(.horizontal, 6.5)
            .padding(.vertical, 2)
            .background(Capsule().fill(bg))
            .fixedSize(horizontal: true, vertical: false)
    }
}
