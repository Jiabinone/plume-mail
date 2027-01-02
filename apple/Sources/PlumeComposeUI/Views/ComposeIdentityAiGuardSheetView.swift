import AppKit
import PlumeAppCore
import PlumeClient
import PlumeComposeKit
import PlumeModels
import SwiftUI

private enum GuardStudioTab: String, CaseIterable, Identifiable {
    case radar, rewrite, disclosure
    var id: String { rawValue }
    func localizedTitle(localeCode: String) -> String {
        ComposeIdentityAiL10n.string("identity_ai.tab.\(rawValue)", localeCode: localeCode)
    }
}

/// `820×580` modal studio for auditing cross-organization recipient risk,
/// running AI external-safe bilingual rewriting with back-translation & Fact Guard,
/// and prepending bilingual external disclosure headers.
package struct ComposeIdentityAiGuardSheetView: View {
    let store: AppStore?
    let accounts: [AccountInfo]
    let to: String
    let cc: String
    let bcc: String
    let localeCode: String
    let isDemoMode: Bool
    let onSwitchAccount: (String) -> Void
    let onReplaceBody: ((String) -> Void)?
    let onPrependNote: ((String) -> Void)?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var selectedTab: GuardStudioTab = .radar
    @State private var liveAccountId: String
    @State private var liveSubject: String
    @State private var liveBody: String

    @State private var targetLanguage: TranslationTargetLanguage
    @State private var rewriteTone: ComposeIdentityRewriteTone = .diplomaticExecutive
    @State private var rewriteResult: ComposeAudienceRewriteResult? = nil
    @State private var editedSanitizedBody: String = ""
    @State private var isRewriting: Bool = false
    @State private var rewriteError: String? = nil

    @State private var disclosureStyle: ComposeDisclosureNoticeStyle = .formalExternalBoundary
    @State private var disclosureLanguage: TranslationTargetLanguage
    @State private var disclosureDraft: ComposeDisclosureNoticeDraft? = nil
    @State private var editedDisclosureText: String = ""
    @State private var isGeneratingDisclosure: Bool = false
    @State private var disclosureError: String? = nil

    @State private var copiedFeedback: Bool = false
    @State private var copyResetTask: Task<Void, Never>? = nil
    @State private var rewriteTask: Task<Void, Never>? = nil
    @State private var disclosureTask: Task<Void, Never>? = nil

    private let selectableLanguages: [TranslationTargetLanguage] = [.zhHans, .en, .ja, .de, .fr, .ko, .es]

    package init(
        store: AppStore?,
        evaluation: ComposeIdentityEvaluation,
        initialAudit: ComposeAudienceAuditReport,
        accounts: [AccountInfo],
        to: String,
        cc: String,
        bcc: String,
        subject: String,
        bodyText: String,
        localeCode: String,
        isDemoMode: Bool,
        onSwitchAccount: @escaping (String) -> Void,
        onReplaceBody: ((String) -> Void)?,
        onPrependNote: ((String) -> Void)?
    ) {
        self.store = store
        self.accounts = accounts
        self.to = to
        self.cc = cc
        self.bcc = bcc
        self.localeCode = localeCode
        self.isDemoMode = isDemoMode
        self.onSwitchAccount = onSwitchAccount
        self.onReplaceBody = onReplaceBody
        self.onPrependNote = onPrependNote

        _liveAccountId = State(initialValue: evaluation.currentAccount?.id ?? accounts.first?.id ?? "")
        _liveSubject = State(initialValue: subject)
        _liveBody = State(initialValue: bodyText)
        let recommended = TranslationTargetLanguage.from(code: initialAudit.recommendedRecipientLanguage)
        _targetLanguage = State(initialValue: recommended)
        _disclosureLanguage = State(initialValue: recommended)
    }

    private var isAiEnabled: Bool { store?.settings.ai.enabled ?? false }
    private var isLocalEndpoint: Bool { store?.settings.ai.isLocalEndpoint ?? false }
    private var isCloudBlockedByPrivacy: Bool {
        (store?.composeTranslateLocalOnly ?? false) && isAiEnabled && !isLocalEndpoint
    }

    private var liveEvaluation: ComposeIdentityEvaluation {
        ComposeIdentityMatcher.evaluate(ComposeIdentityInput(
            currentAccountId: liveAccountId, to: to, cc: cc, bcc: bcc, accounts: accounts
        ))
    }

    private var liveAudit: ComposeAudienceAuditReport {
        ComposeIdentityAiEngine.auditLocally(
            evaluation: liveEvaluation, subject: liveSubject, body: liveBody,
            localeCode: localeCode, isDemoFallback: isDemoMode
        )
    }

    private var liveFactGuard: ComposeIdentityAiFactGuardReport {
        ComposeIdentityAiEngine.verifyFactGuard(
            original: "\(liveSubject)\n\(liveBody)",
            rewritten: editedSanitizedBody,
            externalDomains: liveAudit.externalDomains
        )
    }

    private func l(_ key: String) -> String { ComposeIdentityAiL10n.string(key, localeCode: localeCode) }
    private func lf(_ key: String, _ args: CVarArg...) -> String {
        ComposeIdentityAiL10n.formatArgs(key, localeCode: localeCode, arguments: args)
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)
            tabPickerBar
            Divider().overlay(palette.borderSubtle)

            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    statusBannerIfNeeded
                    switch selectedTab {
                    case .radar: radarTabContent
                    case .rewrite: rewriteTabContent
                    case .disclosure: disclosureTabContent
                    }
                }
                .padding(PlumeMetrics.space4)
            }
            .background(palette.canvasDetail)

            SettingsFooterBar { footerContent }
        }
        .frame(width: 820, height: 580)
        .background(palette.canvasDetail)
        .onChange(of: selectedTab) { _, newTab in
            if newTab == .rewrite && rewriteResult == nil { triggerRewrite(forceRefresh: false) }
            else if newTab == .disclosure && disclosureDraft == nil { triggerDisclosure(forceRefresh: false) }
        }
        .onDisappear {
            rewriteTask?.cancel(); disclosureTask?.cancel(); copyResetTask?.cancel()
        }
    }

    // MARK: - Header & Tabs

    @ViewBuilder
    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.24), lineWidth: 1)
                Image(systemName: "shield.lefthalf.filled.badge.checkmark")
                    .font(.system(size: 14, weight: .semibold)).foregroundStyle(palette.accentAi)
            }.frame(width: 34, height: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text(l("identity_ai.sheet.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                Text(l("identity_ai.sheet.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }
            Spacer(minLength: PlumeMetrics.space2)
            headerBadges
        }.padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space3).background(palette.canvasList)
    }

    @ViewBuilder
    private var headerBadges: some View {
        let audit = liveAudit
        let glossaryCount = TranslationGlossaryStore.shared.enabledCount
        HStack(spacing: 6) {
            statusPill("\(audit.riskLevel.localizedLabel(localeCode: localeCode)) · \(audit.safetyScore)",
                       fg: riskTint(audit.riskLevel), bg: riskSoftBg(audit.riskLevel))
            if selectedTab == .rewrite, let r = rewriteResult {
                sourceBadge(usedLiveAi: r.usedLiveAi, fromCache: r.fromCache, isDemo: r.isDemoFallback)
            } else if selectedTab == .disclosure, let d = disclosureDraft {
                sourceBadge(usedLiveAi: d.usedLiveAi, fromCache: d.fromCache, isDemo: d.isDemoFallback)
            } else if isDemoMode {
                statusPill(l("identity_ai.badge.demo"), fg: palette.accentAi, bg: palette.accentAiSoft)
            }
            if glossaryCount > 0 {
                statusPill(lf("identity_ai.badge.glossary_fmt", Int64(glossaryCount)), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
            }
        }
    }

    @ViewBuilder
    private func sourceBadge(usedLiveAi: Bool, fromCache: Bool, isDemo: Bool) -> some View {
        if fromCache { statusPill(l("identity_ai.badge.cached"), fg: palette.accentPrimary, bg: palette.accentPrimarySoft) }
        else if usedLiveAi { statusPill(l("identity_ai.badge.live"), fg: palette.accentSuccess, bg: palette.accentSuccessSoft) }
        else if isDemo || isDemoMode { statusPill(l("identity_ai.badge.demo"), fg: palette.accentAi, bg: palette.accentAiSoft) }
        else { statusPill(l("identity_ai.badge.local"), fg: palette.inkSecondary, bg: palette.surfaceSubtle) }
    }

    private var tabPickerBar: some View {
        HStack {
            Picker("", selection: $selectedTab) {
                ForEach(GuardStudioTab.allCases) { tab in Text(tab.localizedTitle(localeCode: localeCode)).tag(tab) }
            }
            .pickerStyle(.segmented).labelsHidden().frame(maxWidth: 440)
            Spacer(minLength: PlumeMetrics.space2)
            if isDemoMode && liveBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Button { applyDemoSampleDraft() } label: {
                    Label(l("identity_ai.radar.load_demo"), systemImage: "wand.and.stars")
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, 8)
        .background(palette.canvasList.opacity(0.65))
    }

    @ViewBuilder
    private var statusBannerIfNeeded: some View {
        if isCloudBlockedByPrivacy {
            infoBanner(icon: "lock.shield", tint: palette.accentWarning, softBg: palette.accentWarningSoft,
                       title: l("identity_ai.privacy.blocked_title"), subtitle: l("identity_ai.privacy.blocked_subtitle"))
        } else if !isAiEnabled && !isDemoMode {
            infoBanner(icon: "sparkles.rectangle.stack", tint: palette.accentWarning, softBg: palette.accentWarningSoft,
                       title: l("identity_ai.disabled.title"), subtitle: l("identity_ai.disabled.subtitle"))
        }
    }

    // MARK: - Tab 1: Risk Radar

    private var radarTabContent: some View {
        let audit = liveAudit
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
        return VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            HStack(spacing: PlumeMetrics.space3) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(l("identity_ai.radar.score_title")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text("\(audit.safetyScore)").font(.system(size: 26, weight: .bold).monospacedDigit()).foregroundStyle(riskTint(audit.riskLevel))
                        Text("/ 100").plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkTertiary)
                        statusPill(audit.riskLevel.localizedLabel(localeCode: localeCode), fg: riskTint(audit.riskLevel), bg: riskSoftBg(audit.riskLevel))
                    }
                    Text(audit.localizedSummary(localeCode: localeCode)).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                }
                Spacer(minLength: PlumeMetrics.space3)
                VStack(alignment: .trailing, spacing: 8) {
                    Text(lf("identity_ai.radar.lang_pair_fmt",
                            TranslationTargetLanguage.from(code: audit.detectedDraftLanguage).nativeName,
                            TranslationTargetLanguage.from(code: audit.recommendedRecipientLanguage).nativeName))
                        .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                        .padding(.horizontal, 8).padding(.vertical, 4).background(Capsule().fill(palette.surfaceSubtle))
                    HStack(spacing: 8) {
                        if isDemoMode {
                            Button(l("identity_ai.radar.load_demo")) { applyDemoSampleDraft() }
                                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                        }
                        Button(l("identity_ai.radar.go_rewrite")) {
                            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { selectedTab = .rewrite }
                        }
                        .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                    }
                }
            }
            .padding(PlumeMetrics.space3).background(shape.fill(palette.surfaceCard)).overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))

            VStack(alignment: .leading, spacing: 8) {
                Text(l("identity_ai.radar.matrix_title")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                HStack(spacing: PlumeMetrics.space2) {
                    matrixCard(title: l("identity_ai.radar.from_label"), icon: "person.crop.circle",
                               accent: audit.recommendedSwitchAccount == nil ? palette.accentPrimary : palette.accentWarning,
                               primaryValue: liveEvaluation.currentAccount?.email.address ?? l("identity_ai.radar.none"),
                               secondaryValue: liveEvaluation.currentAccount?.displayName ?? "")
                    matrixCard(title: l("identity_ai.radar.internal_label"), icon: "checkmark.shield", accent: palette.accentSuccess,
                               primaryValue: audit.internalDomain.map { "@\($0)" } ?? l("identity_ai.radar.none"),
                               secondaryValue: audit.internalRecipients.prefix(2).joined(separator: ", "))
                    matrixCard(title: l("identity_ai.radar.external_label"), icon: "globe",
                               accent: audit.externalDomains.isEmpty ? palette.inkTertiary : palette.accentWarning,
                               primaryValue: audit.externalDomains.isEmpty ? l("identity_ai.radar.none") : audit.externalDomains.map { "@\($0)" }.joined(separator: ", "),
                               secondaryValue: audit.externalRecipients.prefix(2).joined(separator: ", "))
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                Text(l("identity_ai.radar.findings_title")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                if audit.findings.isEmpty {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.seal.fill").font(.system(size: 13)).foregroundStyle(palette.accentSuccess)
                        Text(l("identity_ai.radar.no_findings")).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary)
                    }
                    .padding(PlumeMetrics.space3).frame(maxWidth: .infinity, alignment: .leading)
                    .background(shape.fill(palette.accentSuccessSoft.opacity(0.45))).overlay(shape.strokeBorder(palette.accentSuccess.opacity(0.26), lineWidth: 1))
                } else {
                    ForEach(audit.findings) { finding in
                        findingRow(finding, recommendedAccount: audit.recommendedSwitchAccount)
                    }
                }
            }
        }
    }

    private func matrixCard(title: String, icon: String, accent: Color, primaryValue: String, secondaryValue: String) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 11, weight: .semibold)).foregroundStyle(accent)
                Text(title).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkSecondary)
            }
            Text(primaryValue).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                .lineLimit(1).truncationMode(.middle)
            Text(secondaryValue.isEmpty ? "—" : secondaryValue).plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary).lineLimit(1).truncationMode(.tail)
        }
        .padding(10).frame(maxWidth: .infinity, alignment: .leading)
        .background(shape.fill(palette.surfaceCard)).overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func findingRow(_ finding: ComposeAudienceFinding, recommendedAccount: IdentitySwitchRecommendation?) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
        let tint = riskTint(finding.severity)
        let softBg = riskSoftBg(finding.severity)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: finding.kind.systemImage).font(.system(size: 12, weight: .semibold)).foregroundStyle(tint)
                Text(finding.localizedTitle(localeCode: localeCode)).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                Spacer(minLength: 4)
                statusPill(finding.severity.localizedLabel(localeCode: localeCode), fg: tint, bg: softBg)
            }
            Text(finding.localizedDetail(localeCode: localeCode)).plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
            if let excerpt = finding.excerpt, !excerpt.isEmpty {
                HStack(spacing: 5) {
                    Text(l("identity_ai.radar.excerpt_label")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                    Text(excerpt).font(.system(size: 11, weight: .medium, design: .monospaced)).foregroundStyle(tint)
                        .padding(.horizontal, 6).padding(.vertical, 2).background(PlumeMetrics.roundedShape(4).fill(softBg)).lineLimit(1)
                }
            }
            HStack {
                Spacer(minLength: 0)
                if finding.kind == .identityAccountMismatch, let rec = recommendedAccount {
                    Button(lf("identity_ai.radar.switch_btn_fmt", rec.displayName, rec.emailAddress)) {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                            liveAccountId = rec.accountId; onSwitchAccount(rec.accountId)
                        }
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                } else {
                    Button(finding.localizedSuggestedAction(localeCode: localeCode)) {
                        selectedTab = (finding.kind == .mixedInternalExternalAudience || finding.kind == .bccOrExternalDomainExposure) ? .disclosure : .rewrite
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                }
            }
        }
        .padding(10).background(shape.fill(palette.surfaceCard)).overlay(shape.strokeBorder(tint.opacity(0.28), lineWidth: 1))
    }

    // MARK: - Tab 2: External-Safe Bilingual Rewrite

    private var rewriteTabContent: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
        return VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            HStack(spacing: PlumeMetrics.space2) {
                HStack(spacing: 6) {
                    Text(l("identity_ai.rewrite.target_lang")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                    Picker("", selection: $targetLanguage) {
                        ForEach(selectableLanguages) { Text($0.nativeName).tag($0) }
                    }
                    .labelsHidden().frame(width: 120)
                    .onChange(of: targetLanguage) { _, _ in triggerRewrite(forceRefresh: false) }
                }
                HStack(spacing: 6) {
                    Text(l("identity_ai.rewrite.tone")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                    Picker("", selection: $rewriteTone) {
                        ForEach(ComposeIdentityRewriteTone.allCases) { Text($0.localizedTitle(localeCode: localeCode)).tag($0) }
                    }
                    .labelsHidden().frame(width: 140)
                    .onChange(of: rewriteTone) { _, _ in triggerRewrite(forceRefresh: false) }
                }
                Spacer(minLength: 4)
                Button { triggerRewrite(forceRefresh: true) } label: {
                    Label(isRewriting ? l("identity_ai.rewrite.generating") : l("identity_ai.rewrite.refresh"), systemImage: "arrow.clockwise")
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true)).disabled(isRewriting)
            }

            if let rewriteError, !rewriteError.isEmpty { errorBanner(rewriteError) }

            if liveBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && rewriteResult == nil {
                HStack(spacing: 8) {
                    Text(l("identity_ai.rewrite.empty_draft_hint")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                    Spacer(minLength: 8)
                    if isDemoMode {
                        Button(l("identity_ai.radar.load_demo")) {
                            applyDemoSampleDraft(); triggerRewrite(forceRefresh: false)
                        }
                        .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                    }
                }
                .padding(10).background(shape.fill(palette.surfaceCard)).overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
            }

            factGuardStrip

            if let result = rewriteResult {
                VStack(alignment: .leading, spacing: 5) {
                    Text(l("identity_ai.rewrite.removed_title")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                    if result.removedLeakHighlights.isEmpty {
                        Text(l("identity_ai.rewrite.removed_empty")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                    } else {
                        FlowChipsRow(items: result.removedLeakHighlights, fg: palette.accentDanger, bg: palette.accentDangerSoft)
                    }
                }
            }

            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text(l("identity_ai.rewrite.body_label")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                    Spacer()
                    if isRewriting { ProgressView().controlSize(.small) }
                }
                TextEditor(text: $editedSanitizedBody)
                    .font(.system(size: 12.5)).scrollContentBackground(.hidden).foregroundStyle(palette.inkPrimary)
                    .padding(8).frame(minHeight: 132, maxHeight: 168)
                    .background(shape.fill(palette.surfaceCard)).overlay(shape.strokeBorder(palette.borderStrong.opacity(0.65), lineWidth: 1))
            }

            if let result = rewriteResult {
                backTranslationCard(title: l("identity_ai.rewrite.back_translation_title"),
                                    subtitle: l("identity_ai.rewrite.back_translation_subtitle"), text: result.backTranslation)
                VStack(alignment: .leading, spacing: 3) {
                    Text(l("identity_ai.rewrite.reasoning_label")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                    Text(result.reasoningSummary).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                }
                .padding(9).frame(maxWidth: .infinity, alignment: .leading)
                .background(shape.fill(palette.surfaceCard)).overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
        }
    }

    private var factGuardStrip: some View {
        let guardReport = liveFactGuard
        let ok = guardReport.isClean
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return HStack(spacing: 8) {
            Image(systemName: ok ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                .font(.system(size: 12, weight: .semibold)).foregroundStyle(ok ? palette.accentSuccess : palette.accentWarning)
            VStack(alignment: .leading, spacing: 1) {
                Text(l("identity_ai.rewrite.fact_guard_title")).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                Text(ok
                     ? lf("identity_ai.rewrite.fact_guard_clean_fmt", Int64(guardReport.preservedCount), Int64(guardReport.totalCount))
                     : lf("identity_ai.rewrite.fact_guard_drift_fmt", guardReport.missingTokens.prefix(4).joined(separator: ", ")))
                    .plumeFont(PlumeTypography.timestamp).foregroundStyle(ok ? palette.accentSuccess : palette.accentWarning).lineLimit(2)
            }
            Spacer(minLength: 4)
        }
        .padding(.horizontal, 10).padding(.vertical, 8)
        .background(shape.fill((ok ? palette.accentSuccessSoft : palette.accentWarningSoft).opacity(0.6)))
        .overlay(shape.strokeBorder((ok ? palette.accentSuccess : palette.accentWarning).opacity(0.30), lineWidth: 1))
    }

    // MARK: - Tab 3: Bilingual External Disclosure & Routing Note

    private var disclosureTabContent: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
        return VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            VStack(alignment: .leading, spacing: 6) {
                Text(l("identity_ai.disclosure.style_label")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                HStack(spacing: PlumeMetrics.space2) {
                    ForEach(ComposeDisclosureNoticeStyle.allCases) { style in
                        let selected = disclosureStyle == style
                        Button {
                            disclosureStyle = style; triggerDisclosure(forceRefresh: false)
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(style.localizedTitle(localeCode: localeCode)).plumeFont(PlumeTypography.caption).fontWeight(.semibold)
                                    .foregroundStyle(selected ? palette.accentAi : palette.inkPrimary)
                                Text(style.localizedSubtitle(localeCode: localeCode)).plumeFont(PlumeTypography.timestamp)
                                    .foregroundStyle(palette.inkSecondary).lineLimit(2)
                            }
                            .padding(9).frame(maxWidth: .infinity, alignment: .leading)
                            .background(shape.fill(selected ? palette.accentAiSoft : palette.surfaceCard))
                            .overlay(shape.strokeBorder(selected ? palette.accentAi.opacity(0.45) : palette.borderSubtle, lineWidth: 1))
                        }
                        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.98)).focusEffectDisabled()
                    }
                }
            }

            HStack(spacing: PlumeMetrics.space2) {
                Text(l("identity_ai.disclosure.target_lang")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                Picker("", selection: $disclosureLanguage) {
                    ForEach(selectableLanguages) { Text($0.nativeName).tag($0) }
                }
                .labelsHidden().frame(width: 120)
                .onChange(of: disclosureLanguage) { _, _ in triggerDisclosure(forceRefresh: false) }
                Spacer(minLength: 4)
                Button { triggerDisclosure(forceRefresh: true) } label: {
                    Label(isGeneratingDisclosure ? l("identity_ai.disclosure.generating") : l("identity_ai.disclosure.generate"),
                          systemImage: "arrow.clockwise")
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true)).disabled(isGeneratingDisclosure)
            }

            if let disclosureError, !disclosureError.isEmpty { errorBanner(disclosureError) }

            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text(l("identity_ai.disclosure.preview_label")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                    Spacer()
                    if isGeneratingDisclosure { ProgressView().controlSize(.small) }
                }
                TextEditor(text: $editedDisclosureText)
                    .font(.system(size: 12.5)).scrollContentBackground(.hidden).foregroundStyle(palette.inkPrimary)
                    .padding(8).frame(minHeight: 112, maxHeight: 148)
                    .background(shape.fill(palette.surfaceCard)).overlay(shape.strokeBorder(palette.borderStrong.opacity(0.65), lineWidth: 1))
            }

            if let draft = disclosureDraft {
                backTranslationCard(title: l("identity_ai.disclosure.back_translation_title"), subtitle: nil, text: draft.backTranslation)
            }
        }
    }

    // MARK: - Footer

    @ViewBuilder
    private var footerContent: some View {
        let activeText = selectedTab == .disclosure
            ? editedDisclosureText.trimmingCharacters(in: .whitespacesAndNewlines)
            : editedSanitizedBody.trimmingCharacters(in: .whitespacesAndNewlines)

        if selectedTab != .radar {
            Button { copyToPasteboard(activeText) } label: {
                Label(copiedFeedback ? l("identity_ai.footer.copied") : l("identity_ai.footer.copy"),
                      systemImage: copiedFeedback ? "checkmark" : "doc.on.doc")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary)).disabled(activeText.isEmpty)
        }
        Spacer(minLength: 8)
        Button(l("identity_ai.footer.close")) { dismiss() }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary)).keyboardShortcut(.escape, modifiers: [])

        if selectedTab == .radar, let rec = liveEvaluation.recommendation {
            Button { liveAccountId = rec.accountId; onSwitchAccount(rec.accountId) } label: {
                Label(l("identity_ai.drawer.switch_account"), systemImage: "arrow.triangle.swap")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary))
        } else if selectedTab == .rewrite {
            Button {
                guard !activeText.isEmpty else { return }
                onReplaceBody?(activeText); dismiss()
            } label: {
                Label(l("identity_ai.rewrite.replace_btn"), systemImage: "text.badge.checkmark")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary)).disabled(activeText.isEmpty || onReplaceBody == nil)
        } else if selectedTab == .disclosure {
            Button {
                guard !activeText.isEmpty else { return }
                onPrependNote?(activeText); dismiss()
            } label: {
                Label(l("identity_ai.disclosure.prepend_btn"), systemImage: "text.insert")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary)).disabled(activeText.isEmpty || onPrependNote == nil)
        }
    }

    // MARK: - Async Orchestration

    private func applyDemoSampleDraft() {
        let sample = ComposeIdentityAiEngine.demoSampleDraft(localeCode: localeCode)
        liveSubject = sample.subject; liveBody = sample.body
        store?.composeState.subject = sample.subject
        onReplaceBody?(sample.body)
        rewriteResult = nil
    }

    private func triggerRewrite(forceRefresh: Bool) {
        rewriteTask?.cancel()
        rewriteTask = Task { await runSafeRewrite(forceRefresh: forceRefresh) }
    }

    private func applyDemoRewriteFallback(audit: ComposeAudienceAuditReport, glossaryCount: Int) {
        let demo = ComposeIdentityAiEngine.demoSafeRewrite(
            subject: liveSubject, body: liveBody, externalDomains: audit.externalDomains,
            targetLanguage: targetLanguage, tone: rewriteTone, glossaryCount: glossaryCount, uiLocale: localeCode
        )
        rewriteResult = demo; editedSanitizedBody = demo.sanitizedBody
    }

    @MainActor
    private func runSafeRewrite(forceRefresh: Bool) async {
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoMode, localeCode: localeCode)
        let glossaryEntries = TranslationGlossaryStore.shared.enabledEntries
        let glossaryFp = TranslationGlossaryStore.shared.glossaryFingerprint
        let glossaryParams = TranslationGlossaryStore.shared.rpcGlossaryParams
        rewriteError = nil; isRewriting = true; defer { isRewriting = false }

        let audit = liveAudit
        let cacheKey = ComposeIdentityAiEngine.rewriteCacheKey(
            fromDomain: audit.internalDomain ?? "", externalDomains: audit.externalDomains,
            subject: liveSubject, body: liveBody, targetLanguage: targetLanguage,
            tone: rewriteTone, glossaryFingerprint: glossaryFp, uiLocale: localeCode
        )
        if !forceRefresh, !isDemoMode, let client = store?.client,
           let cachedJson = try? await client.getTranslationCache(key: cacheKey),
           let cached = ComposeIdentityAiEngine.decodeRewriteCache(from: cachedJson),
           !(isAiEnabled && !cached.usedLiveAi) {
            guard !Task.isCancelled else { return }
            rewriteResult = cached; editedSanitizedBody = cached.sanitizedBody; return
        }
        if isDemoMode || !isAiEnabled || isCloudBlockedByPrivacy || store == nil {
            applyDemoRewriteFallback(audit: audit, glossaryCount: glossaryEntries.count); return
        }
        do {
            let prompt = ComposeIdentityAiEngine.buildSafeRewritePrompt(
                evaluation: liveEvaluation, audit: audit, subject: liveSubject, body: liveBody,
                targetLanguage: targetLanguage, tone: rewriteTone, uiLocale: localeCode, glossaryEntries: glossaryEntries
            )
            let res = try await store!.client.aiCompleteText(
                system: "Compose Identity Safe Rewrite", prompt: prompt, scenario: "compose",
                outputLanguage: targetLanguage.aiLanguageCode, responseFormat: "json",
                glossary: glossaryParams.isEmpty ? nil : glossaryParams
            )
            guard !Task.isCancelled else { return }
            let parsed = ComposeIdentityAiEngine.parseSafeRewriteResponse(
                rawText: res.text, originalSubject: liveSubject, originalBody: liveBody,
                externalDomains: audit.externalDomains, targetLanguage: targetLanguage, tone: rewriteTone,
                glossaryCount: glossaryEntries.count, usedLiveAi: true, uiLocale: localeCode
            )
            rewriteResult = parsed; editedSanitizedBody = parsed.sanitizedBody
            if let encoded = ComposeIdentityAiEngine.encodeRewriteCache(parsed) { try? await store!.client.setTranslationCache(key: cacheKey, contentJson: encoded) }
        } catch {
            guard !Task.isCancelled else { return }
            if isDemoMode && AiBriefingHelper.isNotConfiguredError(error.localizedDescription) { applyDemoRewriteFallback(audit: audit, glossaryCount: glossaryEntries.count) }
            else { rewriteError = lf("identity_ai.error.request_fmt", error.localizedDescription) }
        }
    }

    private func triggerDisclosure(forceRefresh: Bool) {
        disclosureTask?.cancel()
        disclosureTask = Task { await runDisclosureGeneration(forceRefresh: forceRefresh) }
    }

    private func applyDemoDisclosureFallback(audit: ComposeAudienceAuditReport) {
        let demo = ComposeIdentityAiEngine.demoDisclosureNotice(
            externalDomains: audit.externalDomains, style: disclosureStyle,
            targetLanguage: disclosureLanguage, uiLocale: localeCode
        )
        disclosureDraft = demo; editedDisclosureText = demo.noticeBilingualText
    }

    @MainActor
    private func runDisclosureGeneration(forceRefresh: Bool) async {
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoMode, localeCode: localeCode)
        let glossaryEntries = TranslationGlossaryStore.shared.enabledEntries
        let glossaryParams = TranslationGlossaryStore.shared.rpcGlossaryParams
        disclosureError = nil; isGeneratingDisclosure = true; defer { isGeneratingDisclosure = false }

        let audit = liveAudit
        let cacheKey = ComposeIdentityAiEngine.noticeCacheKey(
            fromDomain: audit.internalDomain ?? "", externalDomains: audit.externalDomains,
            style: disclosureStyle, targetLanguage: disclosureLanguage, uiLocale: localeCode
        )
        if !forceRefresh, !isDemoMode, let client = store?.client,
           let cachedJson = try? await client.getTranslationCache(key: cacheKey),
           let cached = ComposeIdentityAiEngine.decodeNoticeCache(from: cachedJson),
           !(isAiEnabled && !cached.usedLiveAi) {
            guard !Task.isCancelled else { return }
            disclosureDraft = cached; editedDisclosureText = cached.noticeBilingualText; return
        }
        if isDemoMode || !isAiEnabled || isCloudBlockedByPrivacy || store == nil {
            applyDemoDisclosureFallback(audit: audit); return
        }
        do {
            let prompt = ComposeIdentityAiEngine.buildDisclosureNoticePrompt(
                evaluation: liveEvaluation, audit: audit, style: disclosureStyle,
                targetLanguage: disclosureLanguage, uiLocale: localeCode, glossaryEntries: glossaryEntries
            )
            let res = try await store!.client.aiCompleteText(
                system: "Compose External Disclosure Notice", prompt: prompt, scenario: "compose",
                outputLanguage: disclosureLanguage.aiLanguageCode, responseFormat: "json",
                glossary: glossaryParams.isEmpty ? nil : glossaryParams
            )
            guard !Task.isCancelled else { return }
            let parsed = ComposeIdentityAiEngine.parseDisclosureNoticeResponse(
                rawText: res.text, style: disclosureStyle, targetLanguage: disclosureLanguage,
                usedLiveAi: true, uiLocale: localeCode
            )
            disclosureDraft = parsed; editedDisclosureText = parsed.noticeBilingualText
            if let encoded = ComposeIdentityAiEngine.encodeNoticeCache(parsed) { try? await store!.client.setTranslationCache(key: cacheKey, contentJson: encoded) }
        } catch {
            guard !Task.isCancelled else { return }
            if isDemoMode && AiBriefingHelper.isNotConfiguredError(error.localizedDescription) { applyDemoDisclosureFallback(audit: audit) }
            else { disclosureError = lf("identity_ai.error.request_fmt", error.localizedDescription) }
        }
    }

    // MARK: - Shared Helpers

    private func backTranslationCard(title: String, subtitle: String?, text: String) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Image(systemName: "arrow.triangle.2.circlepath").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(palette.accentAi)
                Text(title).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
            }
            if let subtitle, !subtitle.isEmpty {
                Text(subtitle).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
            }
            Text(text).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkPrimary)
                .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                .padding(8).frame(maxWidth: .infinity, alignment: .leading)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.accentAi.opacity(0.24), lineWidth: 1))
        }
        .padding(10).background(shape.fill(palette.accentAiSoft.opacity(0.42)))
        .overlay(shape.strokeBorder(palette.accentAi.opacity(0.20), lineWidth: 1))
    }

    private func infoBanner(icon: String, tint: Color, softBg: Color, title: String, subtitle: String) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return HStack(spacing: 8) {
            Image(systemName: icon).font(.system(size: 12, weight: .semibold)).foregroundStyle(tint)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                Text(subtitle).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
            }
            Spacer(minLength: 4)
            if let store {
                Button(l("identity_ai.open_settings")) {
                    store.selectedSettingsTab = .ai; dismiss(); openSettings()
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }
        }
        .padding(9).background(shape.fill(softBg.opacity(0.6))).overlay(shape.strokeBorder(tint.opacity(0.30), lineWidth: 1))
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 11)).foregroundStyle(palette.accentDanger)
            Text(message).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.accentDanger).fixedSize(horizontal: false, vertical: true)
        }
        .padding(8).frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentDangerSoft))
    }

    private func statusPill(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text).font(.system(size: 10, weight: .semibold)).foregroundStyle(fg)
            .padding(.horizontal, 7).padding(.vertical, 2.5).background(Capsule().fill(bg)).lineLimit(1)
    }

    private func riskTint(_ level: ComposeAudienceRiskLevel) -> Color {
        switch level { case .safe: palette.accentSuccess; case .caution: palette.accentWarning; case .highRisk: palette.accentDanger }
    }
    private func riskSoftBg(_ level: ComposeAudienceRiskLevel) -> Color {
        switch level { case .safe: palette.accentSuccessSoft; case .caution: palette.accentWarningSoft; case .highRisk: palette.accentDangerSoft }
    }
    private func copyToPasteboard(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let pb = NSPasteboard.general; pb.clearContents(); pb.setString(trimmed, forType: .string)
        copiedFeedback = true; copyResetTask?.cancel()
        copyResetTask = Task { try? await Task.sleep(nanoseconds: 1_800_000_000); if !Task.isCancelled { copiedFeedback = false } }
    }
}

private struct FlowChipsRow: View {
    let items: [String]; let fg: Color; let bg: Color
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                    Text(item).font(.system(size: 10.5, weight: .medium, design: .monospaced)).foregroundStyle(fg)
                        .padding(.horizontal, 7).padding(.vertical, 3).background(Capsule().fill(bg)).lineLimit(1)
                }
            }
        }
    }
}
