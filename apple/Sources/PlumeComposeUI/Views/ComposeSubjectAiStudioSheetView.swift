import AppKit
import PlumeAppCore
import PlumeClient
import PlumeComposeKit
import PlumeModels
import SwiftUI

/// 760x560 Atelier sheet for generating 4 cross-cultural email subject variants with
/// native back-translation, mobile length audit, Fact-Lock parity, and spam-trigger guard.
package struct ComposeSubjectAiStudioSheetView: View {
    @Bindable package var store: AppStore
    package let currentSubject: String
    package let bodyText: String
    package let recipientsSummary: String
    package let previousSubjectBackup: String?
    package let isDemoMode: Bool
    package let onApplySubject: (String) -> Void
    package let onRestorePrevious: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var targetLanguage: TranslationTargetLanguage
    @State private var dualLanguageEnabled: Bool = false
    @State private var secondaryLanguage: TranslationTargetLanguage
    @State private var quickHints: Set<ComposeSubjectQuickHint> = []
    @State private var customHint: String = ""
    @State private var report: ComposeSubjectAiReport? = nil
    @State private var isGenerating: Bool = false
    @State private var errorMessage: String? = nil
    @State private var copiedCandidateId: String? = nil
    @State private var generationTask: Task<Void, Never>? = nil
    @State private var copyResetTask: Task<Void, Never>? = nil

    package init(
        store: AppStore,
        currentSubject: String,
        bodyText: String,
        recipientsSummary: String,
        previousSubjectBackup: String?,
        isDemoMode: Bool,
        onApplySubject: @escaping (String) -> Void,
        onRestorePrevious: @escaping () -> Void
    ) {
        self.store = store
        self.currentSubject = currentSubject
        self.bodyText = bodyText
        self.recipientsSummary = recipientsSummary
        self.previousSubjectBackup = previousSubjectBackup
        self.isDemoMode = isDemoMode
        self.onApplySubject = onApplySubject
        self.onRestorePrevious = onRestorePrevious

        let initialTarget = ComposeSubjectAiEngine.recommendedTargetLanguage(
            currentSubject: currentSubject,
            body: bodyText,
            recipientsSummary: recipientsSummary,
            suggestedTarget: store.composeState.suggestedTranslateLanguage,
            uiLocaleCode: store.effectiveLocaleCode
        )
        let initialSecondary: TranslationTargetLanguage = initialTarget == .zhHans ? .en : .zhHans
        _targetLanguage = State(initialValue: initialTarget)
        _secondaryLanguage = State(initialValue: initialSecondary)
    }

    private var localeCode: String { store.effectiveLocaleCode }
    private var isAiEnabled: Bool { store.settings.ai.enabled }
    private var isLocalEndpoint: Bool { store.settings.ai.isLocalEndpoint }
    private var endpointHost: String { store.settings.ai.endpointDisplayHost }
    private var isCloudBlockedByPrivacy: Bool { store.composeTranslateLocalOnly && isAiEnabled && !isLocalEndpoint }

    private var hasDraftContent: Bool {
        !currentSubject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !bodyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var effectiveSubject: String {
        if hasDraftContent { return currentSubject }
        return isDemoMode ? ComposeSubjectAiEngine.sampleDemoDraft(localeCode: localeCode).subject : currentSubject
    }

    private var effectiveBody: String {
        if hasDraftContent { return bodyText }
        return isDemoMode ? ComposeSubjectAiEngine.sampleDemoDraft(localeCode: localeCode).body : bodyText
    }

    private var currentAudit: ComposeSubjectAudit {
        ComposeSubjectAiEngine.auditSubject(effectiveSubject, body: effectiveBody, localeCode: localeCode)
    }

    private var canRestorePrevious: Bool {
        guard let backup = previousSubjectBackup else { return false }
        return backup != currentSubject
    }

    private func l(_ key: String) -> String {
        ComposeSubjectAiL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        ComposeSubjectAiL10n.formatArgs(key, localeCode: localeCode, arguments: args)
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)
            controlsBar
            Divider().overlay(palette.borderSubtle)

            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    statusBanners
                    diagnosticStripCard

                    if !hasDraftContent && !isDemoMode && report == nil {
                        emptyStateCard
                    } else if isGenerating && report == nil {
                        loadingCard
                    } else if let report, !report.candidates.isEmpty {
                        candidateGrid(report.candidates)
                    }
                }
                .padding(PlumeMetrics.space4)
            }
            .background(palette.canvasDetail)

            SettingsFooterBar {
                footerContent
            }
        }
        .frame(minWidth: 720, idealWidth: 760, minHeight: 520, idealHeight: 560)
        .background(palette.canvasDetail)
        .onAppear {
            TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoMode, localeCode: localeCode)
            if report == nil && (hasDraftContent || isDemoMode) {
                triggerGeneration()
            }
        }
        .onChange(of: targetLanguage) { _, newTarget in
            if secondaryLanguage == newTarget {
                secondaryLanguage = newTarget == .zhHans ? .en : .zhHans
            }
            if hasDraftContent || isDemoMode { triggerGeneration() }
        }
        .onChange(of: dualLanguageEnabled) { _, _ in
            if hasDraftContent || isDemoMode { triggerGeneration() }
        }
        .onChange(of: secondaryLanguage) { _, _ in
            if dualLanguageEnabled && (hasDraftContent || isDemoMode) { triggerGeneration() }
        }
        .onDisappear {
            generationTask?.cancel()
            copyResetTask?.cancel()
        }
    }

    // MARK: - Header & Controls

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space2 + 2) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.24), lineWidth: 1)
                Image(systemName: "sparkles")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(l("subj_ai.sheet.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary).lineLimit(1)
                Text(l("subj_ai.sheet.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }
            Spacer(minLength: PlumeMetrics.space2)
            let glossaryCount = TranslationGlossaryStore.shared.enabledCount
            if glossaryCount > 0 {
                badgePill(lf("subj_ai.badge.glossary_fmt", Int64(glossaryCount)), systemImage: "lock.doc", fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
            }
            sourceModeBadge
            Button(l("subj_ai.sheet.close")) { dismiss() }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true)).focusEffectDisabled()
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space3).background(palette.canvasList)
    }

    @ViewBuilder
    private var sourceModeBadge: some View {
        let isDemoBadge = report?.isDemoFallback == true || (!isAiEnabled && isDemoMode) || isCloudBlockedByPrivacy
        if isDemoBadge {
            badgePill(l("subj_ai.badge.demo"), systemImage: "wand.and.stars", fg: palette.accentAi, bg: palette.accentAiSoft)
        } else if isLocalEndpoint {
            let host = endpointHost.isEmpty ? "Local" : endpointHost
            badgePill(lf("subj_ai.badge.local_ai_fmt", host), systemImage: "desktopcomputer", fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
        } else {
            let host = endpointHost.isEmpty ? "Cloud" : endpointHost
            badgePill(lf("subj_ai.badge.cloud_ai_fmt", host), systemImage: "cloud", fg: palette.accentWarning, bg: palette.accentWarningSoft)
        }
    }

    private var controlsBar: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: PlumeMetrics.space2 + 2) {
                languageMenu(
                    label: l("subj_ai.sheet.target_lang"),
                    selection: $targetLanguage,
                    options: TranslationTargetLanguage.allCases
                )

                Toggle(l("subj_ai.sheet.dual_toggle"), isOn: $dualLanguageEnabled)
                    .toggleStyle(.checkbox)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)

                if dualLanguageEnabled {
                    languageMenu(
                        label: l("subj_ai.sheet.dual_secondary"),
                        selection: $secondaryLanguage,
                        options: TranslationTargetLanguage.allCases.filter { $0 != targetLanguage }
                    )
                }

                Spacer(minLength: PlumeMetrics.space2)

                if let report, report.elapsedMs > 0 {
                    Text(lf("subj_ai.badge.elapsed_fmt", Int64(report.elapsedMs)))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                }

                Button {
                    triggerGeneration()
                } label: {
                    HStack(spacing: 5) {
                        if isGenerating {
                            ProgressView()
                                .controlSize(.mini)
                                .scaleEffect(0.75)
                        } else {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 11, weight: .semibold))
                        }
                        Text(isGenerating ? l("subj_ai.sheet.generating") : l("subj_ai.sheet.regenerate"))
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .disabled(isGenerating || (!hasDraftContent && !isDemoMode))
                .focusEffectDisabled()
            }

            HStack(spacing: PlumeMetrics.space2) {
                PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                    ForEach(ComposeSubjectQuickHint.allCases) { hint in
                        let selected = quickHints.contains(hint)
                        Button {
                            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                                if selected {
                                    quickHints.remove(hint)
                                } else {
                                    quickHints.insert(hint)
                                }
                            }
                            if hasDraftContent || isDemoMode {
                                triggerGeneration()
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: hint.sfSymbol)
                                    .font(.system(size: 10, weight: .semibold))
                                Text(hint.localizedTitle(localeCode: localeCode))
                                    .plumeFont(PlumeTypography.timestamp)
                                    .fontWeight(selected ? .semibold : .medium)
                            }
                            .foregroundStyle(selected ? palette.accentAi : palette.inkSecondary)
                            .padding(.horizontal, 8.5)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(selected ? palette.accentAiSoft : palette.surfaceSubtle))
                            .overlay(
                                Capsule().strokeBorder(
                                    selected ? palette.accentAi.opacity(0.36) : palette.borderSubtle,
                                    lineWidth: 1
                                )
                            )
                        }
                        .buttonStyle(PlumePressButtonStyle())
                        .focusEffectDisabled()
                    }
                }
            }

            TextField(l("subj_ai.sheet.hint_placeholder"), text: $customHint)
                .textFieldStyle(.plain)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkPrimary)
                .onSubmit {
                    if !isGenerating && (hasDraftContent || isDemoMode) {
                        triggerGeneration()
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.canvasList.opacity(0.65))
    }

    private func languageMenu(
        label: String,
        selection: Binding<TranslationTargetLanguage>,
        options: [TranslationTargetLanguage]
    ) -> some View {
        HStack(spacing: 5) {
            Text(label)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
            Menu {
                ForEach(options) { lang in
                    Button {
                        selection.wrappedValue = lang
                    } label: {
                        if selection.wrappedValue == lang {
                            Label(lang.nativeName, systemImage: "checkmark")
                        } else {
                            Text(lang.nativeName)
                        }
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "globe")
                        .font(.system(size: 10.5, weight: .semibold))
                    Text(selection.wrappedValue.nativeName)
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 8.5, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)
                }
                .foregroundStyle(palette.accentPrimary)
                .padding(.horizontal, 8.5)
                .padding(.vertical, 4.5)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentPrimarySoft))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.accentPrimary.opacity(0.28), lineWidth: 1))
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .focusEffectDisabled()
        }
    }

    // MARK: - Banners, Diagnostic Strip, & Candidates

    @ViewBuilder
    private var statusBanners: some View {
        if isCloudBlockedByPrivacy {
            bannerCard(
                icon: "lock.shield.fill",
                tint: palette.accentWarning,
                bg: palette.accentWarningSoft,
                title: l("subj_ai.banner.privacy_title"),
                subtitle: l("subj_ai.banner.privacy_subtitle"),
                actionTitle: l("subj_ai.banner.open_settings"),
                action: openAiSettings
            )
        } else if !isAiEnabled && !isDemoMode {
            bannerCard(
                icon: "cpu",
                tint: palette.accentPrimary,
                bg: palette.accentPrimarySoft,
                title: l("subj_ai.banner.disabled_title"),
                subtitle: l("subj_ai.banner.disabled_subtitle"),
                actionTitle: l("subj_ai.banner.open_settings"),
                action: openAiSettings
            )
        }

        if let errorMessage {
            bannerCard(
                icon: "exclamationmark.triangle.fill",
                tint: palette.accentDanger,
                bg: palette.accentDangerSoft,
                title: lf("subj_ai.banner.error_fmt", errorMessage),
                subtitle: nil,
                actionTitle: nil,
                action: nil
            )
        }
    }

    private var diagnosticStripCard: some View {
        let audit = currentAudit
        let scoreTint = audit.score >= 80
            ? palette.accentSuccess
            : (audit.score >= 55 ? palette.accentWarning : palette.accentDanger)
        let scoreBg = audit.score >= 80
            ? palette.accentSuccessSoft
            : (audit.score >= 55 ? palette.accentWarningSoft : palette.accentDangerSoft)

        return PlumeGlassCard(elevation: .flat, accentBarColor: scoreTint) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: PlumeMetrics.space2) {
                    Text(l("subj_ai.audit.title"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkSecondary)

                    badgePill(
                        lf("subj_ai.audit.score_fmt", Int64(audit.score)),
                        systemImage: audit.score >= 80 ? "checkmark.shield" : "gauge.medium",
                        fg: scoreTint,
                        bg: scoreBg
                    )

                    lengthBadge(charCount: audit.charCount, band: audit.lengthBand)

                    Spacer(minLength: PlumeMetrics.space2)

                    if canRestorePrevious {
                        Button {
                            onRestorePrevious()
                        } label: {
                            Label(l("subj_ai.audit.restore"), systemImage: "arrow.uturn.backward")
                        }
                        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                        .focusEffectDisabled()
                    }
                }

                Text(effectiveSubject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                     ? l("subj_ai.audit.empty_subject")
                     : effectiveSubject)
                    .plumeFont(PlumeTypography.rowSubjectUnread)
                    .foregroundStyle(effectiveSubject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? palette.inkTertiary : palette.inkPrimary)
                    .lineLimit(2)

                if audit.issues.isEmpty {
                    Label(l("subj_ai.audit.clean"), systemImage: "checkmark.circle.fill")
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.accentSuccess)
                } else {
                    PlumeFlowLayout(horizontalSpacing: 8, verticalSpacing: 4) {
                        ForEach(audit.issues, id: \.self) { issue in
                            HStack(spacing: 4) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .font(.system(size: 9.5))
                                Text(issue)
                                    .plumeFont(PlumeTypography.timestamp)
                            }
                            .foregroundStyle(palette.accentWarning)
                        }
                    }
                }
            }
        }
    }

    private func candidateGrid(_ candidates: [ComposeSubjectCandidate]) -> some View {
        let columns = [
            GridItem(.flexible(), spacing: PlumeMetrics.space3, alignment: .top),
            GridItem(.flexible(), spacing: PlumeMetrics.space3, alignment: .top),
        ]
        return LazyVGrid(columns: columns, alignment: .leading, spacing: PlumeMetrics.space3) {
            ForEach(candidates) { candidate in
                candidateCard(candidate)
            }
        }
    }

    private func candidateCard(_ candidate: ComposeSubjectCandidate) -> some View {
        let isApplied = candidate.subject == currentSubject
        let isCopied = copiedCandidateId == candidate.id
        let isFactClean = candidate.factCheck.isClean
        let isSpamSafe = candidate.spamRiskFlags.isEmpty

        return PlumeGlassCard(
            elevation: .card,
            accentBarColor: isApplied ? palette.accentSuccess : palette.accentAi,
            borderColor: isApplied ? palette.accentSuccess.opacity(0.45) : nil
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                HStack(spacing: 6) {
                    Image(systemName: candidate.strategy.sfSymbol)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(isApplied ? palette.accentSuccess : palette.accentAi)
                    Text(candidate.strategy.localizedTitle(localeCode: localeCode))
                        .plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                    Spacer(minLength: 4)
                    if isApplied {
                        badgePill(l("subj_ai.card.applied_badge"), systemImage: "checkmark.circle.fill", fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
                    }
                    lengthBadge(charCount: candidate.charCount, band: candidate.lengthBand)
                }

                Text(candidate.subject)
                    .plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                    .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 10).padding(.vertical, 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))

                PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 4) {
                    let factText: String = if !isFactClean {
                        lf("subj_ai.fact.unverified_fmt", candidate.factCheck.unverifiedNumbers.joined(separator: ", "))
                    } else if !candidate.factCheck.preservedFacts.isEmpty {
                        lf("subj_ai.fact.verified_fmt", Int64(candidate.factCheck.preservedFacts.count), Int64(candidate.factCheck.preservedFacts.count))
                    } else {
                        l("subj_ai.fact.clean")
                    }
                    badgePill(
                        factText, systemImage: isFactClean ? "checkmark.shield" : "exclamationmark.triangle",
                        fg: isFactClean ? palette.accentSuccess : palette.accentWarning,
                        bg: isFactClean ? palette.accentSuccessSoft : palette.accentWarningSoft
                    )
                    badgePill(
                        isSpamSafe ? l("subj_ai.spam.clean") : lf("subj_ai.spam.risk_fmt", Int64(candidate.spamRiskFlags.count)),
                        systemImage: isSpamSafe ? "hand.thumbsup" : "exclamationmark.octagon",
                        fg: isSpamSafe ? palette.accentPrimary : palette.accentDanger,
                        bg: isSpamSafe ? palette.accentPrimarySoft : palette.accentDangerSoft
                    )
                    ForEach(candidate.glossaryHits, id: \.self) { term in
                        badgePill(lf("subj_ai.card.glossary_hit_fmt", term), systemImage: "lock.doc", fg: palette.accentAi, bg: palette.accentAiSoft)
                    }
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(l("subj_ai.card.back_translation")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkTertiary)
                    Text(candidate.backTranslation).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary).fixedSize(horizontal: false, vertical: true)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(l("subj_ai.card.cultural_note")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkTertiary)
                    Text(candidate.culturalNote).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
                }

                Divider().overlay(palette.borderSubtle)
                HStack(spacing: PlumeMetrics.space2) {
                    Button { copyCandidate(candidate) } label: {
                        Label(isCopied ? l("subj_ai.card.copied") : l("subj_ai.card.copy"), systemImage: isCopied ? "checkmark" : "doc.on.doc")
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true)).focusEffectDisabled()
                    Spacer(minLength: 4)
                    Button { onApplySubject(candidate.subject); dismiss() } label: {
                        Label(l("subj_ai.card.apply"), systemImage: "checkmark.circle.fill")
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true)).focusEffectDisabled()
                }
            }
        }
    }

    private var emptyStateCard: some View {
        PlumeGlassCard(elevation: .flat) {
            VStack(spacing: PlumeMetrics.space2) {
                Image(systemName: "text.badge.star").font(.system(size: 24)).foregroundStyle(palette.accentAi)
                Text(l("subj_ai.empty.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                Text(l("subj_ai.empty.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).multilineTextAlignment(.center)
                if isDemoMode {
                    Button(l("subj_ai.empty.load_demo")) { triggerGeneration() }
                        .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                }
            }
            .frame(maxWidth: .infinity).padding(.vertical, PlumeMetrics.space4)
        }
    }

    private var loadingCard: some View {
        PlumeGlassCard(elevation: .flat, accentBarColor: palette.accentAi) {
            HStack(spacing: PlumeMetrics.space3) {
                ProgressView().controlSize(.small)
                Text(l("subj_ai.sheet.loading")).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary)
                Spacer()
            }
            .padding(.vertical, PlumeMetrics.space2)
        }
    }

    private var footerContent: some View {
        HStack(spacing: PlumeMetrics.space3) {
            if let detected = report?.detectedBodyLanguage, !detected.isEmpty {
                Label(lf("subj_ai.footer.detected_lang_fmt", detected), systemImage: "text.magnifyingglass")
                    .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
            }
            Spacer(minLength: PlumeMetrics.space2)
            Text(l("subj_ai.footer.tip")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
        }
    }

    // MARK: - Helpers & AI Execution

    private func lengthBadge(charCount: Int, band: ComposeSubjectLengthBand) -> some View {
        let fg: Color = switch band { case .optimal: palette.accentSuccess; case .acceptable: palette.accentWarning; case .truncated: palette.accentDanger }
        let bg: Color = switch band { case .optimal: palette.accentSuccessSoft; case .acceptable: palette.accentWarningSoft; case .truncated: palette.accentDangerSoft }
        return badgePill("\(lf("subj_ai.length.chars_fmt", Int64(charCount))) · \(band.localizedLabel(localeCode: localeCode))", systemImage: "ruler", fg: fg, bg: bg)
    }

    private func badgePill(_ text: String, systemImage: String, fg: Color, bg: Color) -> some View {
        HStack(spacing: 3.5) {
            Image(systemName: systemImage).font(.system(size: 9.5, weight: .semibold))
            Text(text).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).lineLimit(1)
        }
        .foregroundStyle(fg).padding(.horizontal, 7.5).padding(.vertical, 3).background(Capsule().fill(bg))
    }

    private func bannerCard(icon: String, tint: Color, bg: Color, title: String, subtitle: String?, actionTitle: String?, action: (() -> Void)?) -> some View {
        HStack(spacing: PlumeMetrics.space2 + 2) {
            Image(systemName: icon).font(.system(size: 13, weight: .semibold)).foregroundStyle(tint)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                if let subtitle { Text(subtitle).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary) }
            }
            Spacer(minLength: PlumeMetrics.space2)
            if let actionTitle, let action {
                Button(actionTitle, action: action).buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true)).focusEffectDisabled()
            }
        }
        .padding(.horizontal, PlumeMetrics.space3).padding(.vertical, PlumeMetrics.space2)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(bg))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(tint.opacity(0.28), lineWidth: 1))
    }

    private func openAiSettings() { store.selectedSettingsTab = .ai; dismiss(); openSettings() }

    private func copyCandidate(_ candidate: ComposeSubjectCandidate) {
        let pb = NSPasteboard.general; pb.clearContents(); pb.setString(candidate.subject, forType: .string)
        copiedCandidateId = candidate.id; copyResetTask?.cancel()
        copyResetTask = Task { try? await Task.sleep(for: .seconds(1.8)); if !Task.isCancelled { copiedCandidateId = nil } }
    }

    private func triggerGeneration() { generationTask?.cancel(); generationTask = Task { await runGeneration() } }

    @MainActor
    private func runGeneration() async {
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoMode, localeCode: localeCode)
        let glossaryParams = TranslationGlossaryStore.shared.rpcGlossaryParams
        let subj = effectiveSubject
        let body = effectiveBody
        let secondary: TranslationTargetLanguage? = dualLanguageEnabled ? secondaryLanguage : nil

        errorMessage = nil
        isGenerating = true
        defer { isGenerating = false }

        if !isAiEnabled || isCloudBlockedByPrivacy {
            report = ComposeSubjectAiEngine.buildDemoReport(
                currentSubject: subj,
                body: body,
                targetLanguage: targetLanguage,
                secondaryLanguage: secondary,
                quickHints: quickHints,
                customHint: customHint,
                glossary: glossaryParams,
                localeCode: localeCode,
                isDemoFallback: true
            )
            return
        }

        let nativeLang = TranslationTargetLanguage.from(code: localeCode)
        let audit = ComposeSubjectAiEngine.auditSubject(subj, body: body, localeCode: localeCode)
        let system = ComposeSubjectAiEngine.buildSystemPrompt(
            targetLanguage: targetLanguage,
            secondaryLanguage: secondary,
            nativeLanguage: nativeLang,
            glossary: glossaryParams
        )
        let prompt = ComposeSubjectAiEngine.buildUserPrompt(
            currentSubject: subj,
            body: body,
            recipientsSummary: recipientsSummary,
            targetLanguage: targetLanguage,
            secondaryLanguage: secondary,
            quickHints: quickHints,
            customHint: customHint,
            audit: audit
        )

        let started = CFAbsoluteTimeGetCurrent()
        do {
            let res = try await store.client.aiCompleteText(
                system: system,
                prompt: prompt,
                scenario: "compose_polish",
                outputLanguage: targetLanguage.aiLanguageCode,
                responseFormat: "json",
                glossary: glossaryParams.isEmpty ? nil : glossaryParams
            )
            guard !Task.isCancelled else { return }
            let elapsedMs = max(1, Int(((CFAbsoluteTimeGetCurrent() - started) * 1000.0).rounded()))
            report = ComposeSubjectAiEngine.parseAiResponse(
                res.text,
                body: body,
                currentSubject: subj,
                targetLanguage: targetLanguage,
                secondaryLanguage: secondary,
                glossary: glossaryParams,
                localeCode: localeCode,
                elapsedMs: elapsedMs
            )
        } catch {
            guard !Task.isCancelled else { return }
            if isDemoMode && AiBriefingHelper.isNotConfiguredError(error.localizedDescription) {
                report = ComposeSubjectAiEngine.buildDemoReport(
                    currentSubject: subj,
                    body: body,
                    targetLanguage: targetLanguage,
                    secondaryLanguage: secondary,
                    quickHints: quickHints,
                    customHint: customHint,
                    glossary: glossaryParams,
                    localeCode: localeCode,
                    isDemoFallback: true
                )
            } else {
                errorMessage = error.localizedDescription
            }
        }
    }
}
