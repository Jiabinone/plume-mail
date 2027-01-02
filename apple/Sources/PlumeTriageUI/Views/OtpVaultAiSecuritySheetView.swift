import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeTriageKit
import SwiftUI

package enum OtpVaultSecurityStudioTab: String, CaseIterable, Identifiable, Sendable {
    case decode
    case escalation

    package var id: String { rawValue }

    package func localizedTitle(localeCode: String) -> String {
        OtpVaultAiDecoderL10n.string("otp_ai.studio.tab.\(rawValue)", localeCode: localeCode)
    }
}

/// 840×620 Atelier Studio Sheet for OTP Multilingual Authorization Decoding,
/// Queue Burst-Anomaly Radar inspection, and Zero-Leak Security Escalation drafting.
package struct OtpVaultAiSecuritySheetView: View {
    @Bindable package var store: AppStore
    package let otpMessages: [MessageSummary]
    package let initialMessageId: String?
    package let initialTab: OtpVaultSecurityStudioTab

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openWindow) private var openWindow
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var activeTab: OtpVaultSecurityStudioTab
    @State private var selectedMessageId: String?
    @State private var decodeTargetLanguage: TranslationTargetLanguage
    @State private var incidentTargetLanguage: TranslationTargetLanguage = .en
    @State private var incidentMode: OtpIncidentResponseMode = .unauthorizedAttemptReport

    @State private var bodiesById: [String: String] = [:]
    @State private var decodeResult: OtpVaultAiDecodeResult? = nil
    @State private var incidentDraft: OtpVaultAiIncidentDraft? = nil

    @State private var editedRecipient: String = ""
    @State private var editedSubject: String = ""
    @State private var editedBody: String = ""
    @State private var backTranslatedSubject: String = ""
    @State private var backTranslatedBody: String = ""
    @State private var autoRedactedCount: Int = 0

    @State private var isDecoding: Bool = false
    @State private var isDrafting: Bool = false
    @State private var isSyncingBackTranslation: Bool = false
    @State private var transientToast: String? = nil

    @State private var decodeTask: Task<Void, Never>? = nil
    @State private var draftTask: Task<Void, Never>? = nil
    @State private var backTranslateTask: Task<Void, Never>? = nil
    @State private var toastTask: Task<Void, Never>? = nil

    package init(store: AppStore, otpMessages: [MessageSummary], initialMessageId: String? = nil, initialTab: OtpVaultSecurityStudioTab = .decode) {
        self.store = store
        self.otpMessages = otpMessages
        self.initialMessageId = initialMessageId
        self.initialTab = initialTab
        _activeTab = State(initialValue: initialTab)
        _selectedMessageId = State(initialValue: initialMessageId ?? otpMessages.first?.id)
        _decodeTargetLanguage = State(initialValue: OtpVaultAiDecoderEngine.nativeUiLanguage(for: store.effectiveLocaleCode))
    }

    private var localeCode: String { store.effectiveLocaleCode }
    private var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo") }
    private var isAiLive: Bool { !isDemoActive && store.settings.ai.enabled }
    private var uiNativeLanguage: TranslationTargetLanguage { OtpVaultAiDecoderEngine.nativeUiLanguage(for: localeCode) }

    private func l(_ key: String) -> String { OtpVaultAiDecoderL10n.string(key, localeCode: localeCode) }
    private func lf(_ key: String, _ args: CVarArg...) -> String {
        String(format: l(key), locale: Locale(identifier: OtpVaultAiDecoderL10n.resolvedLocaleCode(from: localeCode)), arguments: args)
    }

    private var selectedMessage: MessageSummary? {
        if let selectedMessageId, let match = otpMessages.first(where: { $0.id == selectedMessageId }) { return match }
        return otpMessages.first
    }

    private var burstReport: OtpBurstAnomalyReport { OtpVaultAiDecoderEngine.analyzeBurstAnomalies(messages: otpMessages, now: .now, localeCode: localeCode) }
    private var queueItems: [OtpQueueSecurityItem] { OtpVaultAiDecoderEngine.buildQueueItems(messages: otpMessages, burstReport: burstReport, localeCode: localeCode) }
    private var protectedCodesForSelected: [String] {
        guard let msg = selectedMessage else { return [] }
        return OtpVaultAiDecoderEngine.collectedOtpCandidates(for: msg, body: bodiesById[msg.id] ?? "")
    }
    private var liveDraftFactGuard: OtpSecurityFactGuard {
        guard let decodeResult else { return .clean }
        return OtpVaultAiDecoderEngine.verifySecurityFacts(facts: decodeResult.facts, against: "\(editedSubject)\n\(editedBody)", protectedCodes: protectedCodesForSelected, redactedAttemptCount: autoRedactedCount)
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            burstRadarBanner
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            HStack(spacing: 0) {
                leftQueueRail.frame(width: 268)
                Rectangle().fill(palette.borderSubtle).frame(width: 1)
                rightWorkspacePane.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .background(palette.canvasDetail)
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            footerBar
        }
        .frame(width: 840, height: 620)
        .background(palette.canvasDetail)
        .task {
            let initial = selectedMessage
            selectedMessageId = initial?.id
            if let initial {
                incidentTargetLanguage = OtpVaultAiDecoderEngine.defaultIncidentLanguage(for: initial, body: bodiesById[initial.id])
            }
            triggerDecode(forceRefresh: false)
        }
        .onChange(of: editedSubject) { _, newValue in enforceZeroLeakOnEdits(subject: newValue, body: editedBody) }
        .onChange(of: editedBody) { _, newValue in enforceZeroLeakOnEdits(subject: editedSubject, body: newValue) }
        .onDisappear { decodeTask?.cancel(); draftTask?.cancel(); backTranslateTask?.cancel(); toastTask?.cancel() }
    }

    // MARK: - Header & Burst Radar

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.24), lineWidth: 1))
                Image(systemName: "shield.lefthalf.filled.badge.checkmark").font(.system(size: 13.5, weight: .semibold)).foregroundStyle(palette.accentAi)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(l("otp_ai.studio.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary).lineLimit(1)
                    let modeKey = isDemoActive ? "otp_ai.drawer.mode_demo" : (decodeResult?.usedLiveAi == true ? "otp_ai.drawer.mode_live" : "otp_ai.drawer.mode_local")
                    pillBadge(l(modeKey), fg: palette.accentAi, bg: palette.accentAiSoft)
                    if decodeResult?.cached == true { pillBadge(l("otp_ai.drawer.mode_cached"), fg: palette.accentPrimary, bg: palette.accentPrimarySoft) }
                    if let count = decodeResult?.glossaryTermCount, count > 0 {
                        pillBadge(lf("otp_ai.studio.glossary_badge", Int64(count)), fg: palette.accentOtp, bg: palette.accentOtpSoft)
                    }
                }
                Text(l("otp_ai.studio.subtitle")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            PlumeIconButton(systemImage: "arrow.clockwise", isDisabled: isDecoding || isDrafting || selectedMessage == nil, size: 26, iconSize: 11.5, helpText: l("otp_ai.studio.refresh_help"), accessibilityLabelText: l("otp_ai.studio.refresh_help")) {
                triggerDecode(forceRefresh: true)
            }
            PlumeIconButton(systemImage: "xmark", size: 26, iconSize: 11, helpText: l("otp_ai.studio.close"), accessibilityLabelText: l("otp_ai.studio.close")) {
                dismiss()
            }
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space3).background(palette.surfaceCard)
    }

    private var burstRadarBanner: some View {
        let isAnom = burstReport.isAnomalous
        let tint = isAnom ? palette.accentWarning : palette.accentSuccess
        let fill = isAnom ? palette.accentWarningSoft : palette.accentSuccessSoft.opacity(0.6)
        return HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: isAnom ? "waveform.path.ecg.rectangle.fill" : "checkmark.shield.fill")
                .font(.system(size: 12, weight: .semibold)).foregroundStyle(tint)
            Text(burstReport.summaryHeadline)
                .font(.system(size: 11.5, weight: isAnom ? .semibold : .medium)).foregroundStyle(palette.inkPrimary).lineLimit(2)
            Spacer(minLength: 4)
            if isAnom {
                pillBadge(lf("otp_ai.drawer.burst_badge", Int64(burstReport.recentBurstCount)), fg: palette.accentWarning, bg: palette.surfaceCardElevated)
            }
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, 7).background(fill)
    }

    // MARK: - Left Queue Rail

    private var leftQueueRail: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack {
                Text(lf("otp_ai.studio.queue_title", Int64(queueItems.count)))
                    .plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                Spacer()
                if isDecoding { ProgressView().controlSize(.small).scaleEffect(0.75) }
            }
            if queueItems.isEmpty {
                Text(l("otp_ai.studio.empty_queue")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkTertiary).padding(.top, PlumeMetrics.space4)
                Spacer()
            } else {
                ScrollView { LazyVStack(spacing: 6) { ForEach(queueItems) { queueRowCard($0) } } }
            }
        }
        .padding(PlumeMetrics.space3).background(palette.canvasList.opacity(0.6))
    }

    private func queueRowCard(_ item: OtpQueueSecurityItem) -> some View {
        let isSelected = selectedMessage?.id == item.id
        let colors = riskColors(item.riskLevel)
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
        return Button { selectQueueMessage(item.message) } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 5) {
                    Circle().fill(colors.fg).frame(width: 6.5, height: 6.5)
                    Text(OtpVaultAiDecoderEngine.languageShortTag(item.detectedLanguage))
                        .font(.system(size: 9, weight: .bold, design: .monospaced)).foregroundStyle(palette.inkSecondary)
                        .padding(.horizontal, 4).padding(.vertical, 1).background(PlumeMetrics.roundedShape(3).fill(palette.surfaceSubtle))
                    Text(item.serviceName).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(palette.inkPrimary).lineLimit(1).truncationMode(.tail)
                    Spacer(minLength: 2)
                    Text(item.maskedCode).font(.system(size: 10, weight: .semibold, design: .monospaced)).foregroundStyle(palette.inkTertiary)
                }
                Text(item.message.subject).font(.system(size: 11)).foregroundStyle(palette.inkSecondary).lineLimit(1).truncationMode(.tail)
                HStack(spacing: 4) {
                    Image(systemName: item.actionCategory.systemImage).font(.system(size: 9, weight: .semibold)).foregroundStyle(colors.fg)
                    Text(item.actionCategory.localizedTitle(localeCode: localeCode)).font(.system(size: 10, weight: .medium)).foregroundStyle(colors.fg).lineLimit(1)
                    Spacer()
                    if item.isBurstFlagged { Image(systemName: "flame.fill").font(.system(size: 9)).foregroundStyle(palette.accentWarning) }
                }
            }
            .padding(8)
            .background(shape.fill(isSelected ? palette.surfaceSelection : palette.surfaceCard))
            .overlay(shape.strokeBorder(isSelected ? palette.surfaceSelectionBorder : palette.borderSubtle, lineWidth: isSelected ? 1.25 : 1))
            .contentShape(shape)
        }
        .buttonStyle(PlumePressButtonStyle()).focusEffectDisabled()
    }

    // MARK: - Right Workspace

    private var rightWorkspacePane: some View {
        VStack(spacing: 0) {
            workspaceToolbar
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    if activeTab == .decode { decodeTabContent } else { escalationTabContent }
                }
                .padding(PlumeMetrics.space4)
            }
        }
    }

    private var workspaceToolbar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            ForEach(OtpVaultSecurityStudioTab.allCases) { tab in
                let isSelected = activeTab == tab
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { activeTab = tab }
                    if tab == .escalation && incidentDraft == nil { triggerIncidentDraft(forceRefresh: false) }
                } label: {
                    Text(tab.localizedTitle(localeCode: localeCode))
                        .font(.system(size: 11.5, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(isSelected ? palette.accentAi : palette.inkSecondary)
                        .padding(.horizontal, 11).padding(.vertical, 5)
                        .background(Capsule().fill(isSelected ? palette.accentAiSoft : Color.clear))
                        .overlay(Capsule().strokeBorder(isSelected ? palette.accentAi.opacity(0.30) : Color.clear, lineWidth: 1))
                }
                .buttonStyle(PlumePressButtonStyle()).focusEffectDisabled()
            }
            Spacer()
            if activeTab == .decode {
                HStack(spacing: 4) {
                    Text(l("otp_ai.studio.decode_lang_label")).font(.system(size: 10.5)).foregroundStyle(palette.inkTertiary)
                    languageMenu(selection: $decodeTargetLanguage) { triggerDecode(forceRefresh: false) }
                }
            }
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space2).background(palette.surfaceCard)
    }

    // MARK: - Tab 1: Bilingual Decode

    @ViewBuilder
    private var decodeTabContent: some View {
        if isDecoding && decodeResult == nil {
            HStack(spacing: PlumeMetrics.space2) {
                ProgressView().controlSize(.small)
                Text(l("otp_ai.studio.loading_decode")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
            }.padding(.top, PlumeMetrics.space4)
        } else if let decode = decodeResult {
            verdictHeroCard(decode)
            factsGridCard(decode.facts)
            sideBySideExcerptCard(decode)
            checklistCard(decode)
        } else {
            Text(l("otp_ai.studio.empty_queue")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkTertiary)
        }
    }

    private func verdictHeroCard(_ decode: OtpVaultAiDecodeResult) -> some View {
        let colors = riskColors(decode.riskLevel)
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: 8) {
                Image(systemName: decode.actionCategory.systemImage).font(.system(size: 14, weight: .semibold)).foregroundStyle(colors.fg)
                Text(decode.actionCategory.localizedTitle(localeCode: localeCode)).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                pillBadge(decode.riskLevel.localizedTitle(localeCode: localeCode), fg: colors.fg, bg: palette.surfaceCardElevated)
                Spacer()
                if decode.riskLevel != .routine {
                    Button {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { activeTab = .escalation }
                        if incidentDraft == nil { triggerIncidentDraft(forceRefresh: false) }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "hand.raised.shield.fill").font(.system(size: 10, weight: .semibold))
                            Text(l("otp_ai.decode.cta_escalate")).font(.system(size: 10.5, weight: .semibold))
                        }
                        .foregroundStyle(palette.accentDanger).padding(.horizontal, 8).padding(.vertical, 4)
                        .background(Capsule().fill(palette.surfaceCardElevated))
                        .overlay(Capsule().strokeBorder(palette.accentDanger.opacity(0.32), lineWidth: 1))
                    }.buttonStyle(PlumePressButtonStyle()).focusEffectDisabled()
                }
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(l("otp_ai.decode.consequence_title")).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(colors.fg)
                Text(decode.plainLanguageWarning).plumeFont(PlumeTypography.callout).fontWeight(.medium).foregroundStyle(palette.inkPrimary).fixedSize(horizontal: false, vertical: true)
            }
            Text(decode.bilingualActionSummary).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
        }
        .padding(PlumeMetrics.space3)
        .background(shape.fill(colors.bg.opacity(palette.isDark ? 0.50 : 0.65)))
        .overlay(shape.strokeBorder(colors.fg.opacity(0.30), lineWidth: 1))
    }

    private func factsGridCard(_ facts: OtpExtractedSecurityFacts) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        let domainLabel = facts.domainConsistent ? l("otp_ai.decode.domain_ok") : l("otp_ai.decode.domain_mismatch")
        return VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack {
                Text(l("otp_ai.decode.facts_title")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                Spacer()
                pillBadge(domainLabel, fg: facts.domainConsistent ? palette.accentSuccess : palette.accentDanger, bg: facts.domainConsistent ? palette.accentSuccessSoft : palette.accentDangerSoft)
            }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 8) {
                factTile(label: l("otp_ai.decode.fact.service"), value: facts.serviceName)
                factTile(label: l("otp_ai.decode.fact.domain"), value: facts.senderDomain, highlight: !facts.domainConsistent)
                factTile(label: l("otp_ai.decode.fact.ip"), value: facts.ipAddress ?? l("otp_ai.decode.fact.unknown"))
                factTile(label: l("otp_ai.decode.fact.location"), value: facts.location ?? l("otp_ai.decode.fact.unknown"))
                factTile(label: l("otp_ai.decode.fact.device"), value: facts.deviceInfo ?? l("otp_ai.decode.fact.unknown"))
                factTile(label: facts.amountDisplay != nil ? l("otp_ai.decode.fact.amount") : l("otp_ai.decode.fact.expiry"), value: facts.amountDisplay ?? facts.expiryDisplay ?? l("otp_ai.decode.fact.unknown"), highlight: facts.amountDisplay != nil)
            }
        }
        .padding(PlumeMetrics.space3).background(shape.fill(palette.surfaceCard)).overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func factTile(label: String, value: String, highlight: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.system(size: 10, weight: .medium)).foregroundStyle(palette.inkTertiary)
            Text(value).font(.system(size: 11.5, weight: highlight ? .bold : .semibold)).foregroundStyle(highlight ? palette.accentDanger : palette.inkPrimary).lineLimit(1).truncationMode(.middle)
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 8).padding(.vertical, 6)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
    }

    private func sideBySideExcerptCard(_ decode: OtpVaultAiDecodeResult) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            Text(l("otp_ai.decode.side_by_side")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
            HStack(alignment: .top, spacing: 10) {
                excerptColumn(title: lf("otp_ai.decode.original_label", OtpVaultAiDecoderEngine.languageShortTag(decode.facts.detectedLanguage)), body: decode.originalExcerpt, tint: palette.inkSecondary)
                excerptColumn(title: lf("otp_ai.decode.translated_label", decodeTargetLanguage.nativeName), body: decode.translatedExcerpt, tint: palette.accentAi)
            }
        }
        .padding(PlumeMetrics.space3).background(shape.fill(palette.surfaceCard)).overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func excerptColumn(title: String, body: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.system(size: 10, weight: .bold)).foregroundStyle(tint)
            Text(body).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(8)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
    }

    private func checklistCard(_ decode: OtpVaultAiDecodeResult) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(l("otp_ai.decode.checklist_title")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                Spacer()
                factGuardBadge(decode.factGuard)
            }
            ForEach(Array(decode.safetyChecklist.enumerated()), id: \.offset) { _, step in
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "checkmark.circle.fill").font(.system(size: 11)).foregroundStyle(palette.accentOtp).padding(.top, 1.5)
                    Text(step).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(PlumeMetrics.space3).background(shape.fill(palette.surfaceCard)).overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Tab 2: Security Escalation Studio

    private var escalationTabContent: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            HStack(spacing: PlumeMetrics.space2) {
                Text(l("otp_ai.escalation.mode_title")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                Spacer()
                let zeroLeakText = autoRedactedCount > 0 ? lf("otp_ai.escalation.zero_leak_stripped", Int64(autoRedactedCount)) : l("otp_ai.escalation.zero_leak_badge")
                pillBadge(zeroLeakText, fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
            }
            HStack(spacing: 6) {
                ForEach(OtpIncidentResponseMode.allCases) { mode in
                    let isSelected = incidentMode == mode
                    Button {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { incidentMode = mode }
                        triggerIncidentDraft(forceRefresh: false)
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: mode.systemImage).font(.system(size: 10, weight: .semibold))
                            Text(mode.localizedTitle(localeCode: localeCode)).font(.system(size: 11, weight: isSelected ? .semibold : .medium)).lineLimit(1)
                        }
                        .foregroundStyle(isSelected ? palette.accentDanger : palette.inkSecondary).padding(.horizontal, 9).padding(.vertical, 5)
                        .background(Capsule().fill(isSelected ? palette.accentDangerSoft : palette.surfaceCard))
                        .overlay(Capsule().strokeBorder(isSelected ? palette.accentDanger.opacity(0.35) : palette.borderSubtle, lineWidth: 1))
                    }.buttonStyle(PlumePressButtonStyle()).focusEffectDisabled()
                }
                Spacer()
                HStack(spacing: 4) {
                    Text(l("otp_ai.escalation.vendor_lang")).font(.system(size: 10.5)).foregroundStyle(palette.inkTertiary)
                    languageMenu(selection: $incidentTargetLanguage) { triggerIncidentDraft(forceRefresh: false) }
                }
            }
            if isDrafting && incidentDraft == nil {
                HStack(spacing: PlumeMetrics.space2) {
                    ProgressView().controlSize(.small)
                    Text(l("otp_ai.studio.loading_draft")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                }.padding(.vertical, PlumeMetrics.space2)
            }
            draftEditorCard
            backTranslationCard
        }
    }

    private var draftEditorCard: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(l("otp_ai.escalation.recipient_label")).font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.inkSecondary).frame(width: 52, alignment: .leading)
                TextField(l("otp_ai.escalation.recipient_placeholder"), text: $editedRecipient).textFieldStyle(.plain).font(.system(size: 12)).foregroundStyle(palette.inkPrimary)
                    .padding(.horizontal, 8).padding(.vertical, 5).background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
            }
            HStack(spacing: 8) {
                Text(l("otp_ai.escalation.subject_label")).font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.inkSecondary).frame(width: 52, alignment: .leading)
                TextField("", text: $editedSubject).textFieldStyle(.plain).font(.system(size: 12, weight: .medium)).foregroundStyle(palette.inkPrimary)
                    .padding(.horizontal, 8).padding(.vertical, 5).background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
            }
            Text(l("otp_ai.escalation.body_label")).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(palette.inkSecondary)
            TextEditor(text: $editedBody).font(.system(size: 12)).foregroundStyle(palette.inkPrimary).scrollContentBackground(.hidden)
                .frame(minHeight: 150, maxHeight: 185).padding(6)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
        .padding(PlumeMetrics.space3).background(shape.fill(palette.surfaceCard)).overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private var backTranslationCard: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(lf("otp_ai.escalation.back_translation_title", uiNativeLanguage.nativeName)).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                Spacer()
                PlumeSubtlePillButton(title: isSyncingBackTranslation ? l("otp_ai.escalation.resyncing") : l("otp_ai.escalation.resync_back"), systemImage: "arrow.triangle.2.circlepath", horizontalPadding: 8, isLoading: isSyncingBackTranslation) {
                    syncBackTranslation()
                }
            }
            if !backTranslatedSubject.isEmpty {
                Text(backTranslatedSubject).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(palette.inkPrimary)
            }
            Text(backTranslatedBody).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
        }
        .padding(PlumeMetrics.space3).background(shape.fill(palette.surfaceCard)).overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Footer

    private var footerBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            factGuardBadge(activeTab == .decode ? (decodeResult?.factGuard ?? .clean) : liveDraftFactGuard)
            if let transientToast { pillBadge(transientToast, fg: palette.accentSuccess, bg: palette.accentSuccessSoft) }
            Spacer(minLength: PlumeMetrics.space2)
            PlumeSubtlePillButton(title: l("otp_ai.action.copy_record"), systemImage: "doc.on.doc", horizontalPadding: 9, isDisabled: decodeResult == nil && editedBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) {
                copyBilingualRecord()
            }
            PlumeSubtlePillButton(title: l("otp_ai.action.open_compose"), systemImage: "paperplane.fill", prominentTint: palette.accentDanger, horizontalPadding: 11, isDisabled: selectedMessage == nil) {
                openSafeComposeDraft()
            }
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space2 + 2).background(palette.surfaceCard)
    }

    // MARK: - Async Decode & Escalation Pipeline

    private func selectQueueMessage(_ message: MessageSummary) {
        selectedMessageId = message.id
        incidentTargetLanguage = OtpVaultAiDecoderEngine.defaultIncidentLanguage(for: message, body: bodiesById[message.id])
        incidentDraft = nil
        triggerDecode(forceRefresh: false)
    }

    private func triggerDecode(forceRefresh: Bool) {
        decodeTask?.cancel()
        decodeTask = Task { @MainActor in await runDecode(forceRefresh: forceRefresh) }
    }

    private func triggerIncidentDraft(forceRefresh: Bool) {
        draftTask?.cancel()
        draftTask = Task { @MainActor in await runIncidentDraft(forceRefresh: forceRefresh) }
    }

    private func hydrateBody(for msg: MessageSummary) async -> String {
        if let cached = bodiesById[msg.id] { return cached }
        if let detail = store.selectedDetail, detail.summary.id == msg.id {
            bodiesById[msg.id] = detail.textBody
            return detail.textBody
        }
        if let detail = try? await store.client.readMessage(id: msg.id, allowRemote: false) {
            bodiesById[msg.id] = detail.textBody
            return detail.textBody
        }
        return msg.snippet
    }

    private func runDecode(forceRefresh: Bool) async {
        guard let msg = selectedMessage else { return }
        isDecoding = true
        defer { isDecoding = false }

        store.configureTranslationGlossaryForCurrentMode()
        let glossaryEntries = TranslationGlossaryStore.shared.enabledEntries
        let glossaryFp = TranslationGlossaryStore.shared.glossaryFingerprint
        let bodyText = await hydrateBody(for: msg)
        guard !Task.isCancelled else { return }

        let targetLang = decodeTargetLanguage
        let localFallback = OtpVaultAiDecoderEngine.localPreAssess(
            message: msg, body: bodyText, code: msg.otpCode, localeCode: localeCode,
            targetLanguage: targetLang, glossaryCount: glossaryEntries.count, isDemo: isDemoActive
        )
        let hash = OtpVaultAiDecoderEngine.contentHash(subject: msg.subject, body: bodyText)
        let cacheKey = OtpVaultAiDecoderEngine.decodeCacheKey(messageId: msg.id, contentHash: hash, targetLanguage: targetLang, glossaryFingerprint: glossaryFp)
        if !forceRefresh, !isDemoActive,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           let cached = OtpVaultAiDecoderEngine.decodeEnvelope(cachedJson, as: OtpVaultAiDecodeResult.self) {
            guard !Task.isCancelled else { return }
            decodeResult = cached.withCachedFlag(true)
            if activeTab == .escalation || incidentDraft == nil { triggerIncidentDraft(forceRefresh: false) }
            return
        }
        if isAiLive {
            let prompt = OtpVaultAiDecoderEngine.buildDecodePrompt(message: msg, body: bodyText, localFallback: localFallback, targetLanguage: targetLang, glossaryEntries: glossaryEntries)
            if let res = try? await store.client.aiCompleteText(
                system: "OTP Forensic Decode", prompt: prompt, scenario: "analysis",
                outputLanguage: targetLang.aiLanguageCode, responseFormat: "json",
                glossary: OtpVaultAiDecoderEngine.glossaryParams(from: glossaryEntries)
            ), !Task.isCancelled {
                let parsed = OtpVaultAiDecoderEngine.parseDecodeResponse(rawText: res.text, message: msg, body: bodyText, localFallback: localFallback, targetLanguage: targetLang, glossaryCount: glossaryEntries.count)
                decodeResult = parsed
                if let encoded = OtpVaultAiDecoderEngine.encodeEnvelope(parsed) { try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded) }
                if activeTab == .escalation || incidentDraft == nil { triggerIncidentDraft(forceRefresh: false) }
                return
            }
        }

        guard !Task.isCancelled else { return }
        decodeResult = localFallback
        if activeTab == .escalation || incidentDraft == nil { triggerIncidentDraft(forceRefresh: false) }
    }

    private func runIncidentDraft(forceRefresh: Bool) async {
        guard let msg = selectedMessage else { return }
        isDrafting = true
        defer { isDrafting = false }

        store.configureTranslationGlossaryForCurrentMode()
        let glossaryEntries = TranslationGlossaryStore.shared.enabledEntries
        let glossaryFp = TranslationGlossaryStore.shared.glossaryFingerprint
        let bodyText = await hydrateBody(for: msg)
        guard !Task.isCancelled else { return }

        let activeDecode = decodeResult ?? OtpVaultAiDecoderEngine.localPreAssess(
            message: msg, body: bodyText, code: msg.otpCode, localeCode: localeCode,
            targetLanguage: decodeTargetLanguage, glossaryCount: glossaryEntries.count, isDemo: isDemoActive
        )
        let targetLang = incidentTargetLanguage, mode = incidentMode
        let cacheKey = OtpVaultAiDecoderEngine.incidentCacheKey(messageId: msg.id, mode: mode, targetLanguage: targetLang, localeCode: localeCode, glossaryFingerprint: glossaryFp)
        if !forceRefresh, !isDemoActive,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           let cached = OtpVaultAiDecoderEngine.decodeEnvelope(cachedJson, as: OtpVaultAiIncidentDraft.self) {
            guard !Task.isCancelled else { return }
            applyDraft(cached); return
        }
        if isAiLive {
            let prompt = OtpVaultAiDecoderEngine.buildIncidentDraftPrompt(message: msg, body: bodyText, decodeResult: activeDecode, mode: mode, targetLanguage: targetLang, uiLocale: localeCode, glossaryEntries: glossaryEntries)
            if let res = try? await store.client.aiCompleteText(
                system: "OTP Incident Outreach Draft", prompt: prompt, scenario: "compose",
                outputLanguage: targetLang.aiLanguageCode, responseFormat: "json",
                glossary: OtpVaultAiDecoderEngine.glossaryParams(from: glossaryEntries)
            ), !Task.isCancelled {
                let parsed = OtpVaultAiDecoderEngine.parseIncidentDraftResponse(rawText: res.text, message: msg, body: bodyText, decodeResult: activeDecode, mode: mode, targetLanguage: targetLang, uiLocale: localeCode)
                applyDraft(parsed)
                if let encoded = OtpVaultAiDecoderEngine.encodeEnvelope(parsed) { try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded) }
                return
            }
        }
        guard !Task.isCancelled else { return }
        applyDraft(OtpVaultAiDecoderEngine.localIncidentDraft(message: msg, body: bodyText, decodeResult: activeDecode, mode: mode, targetLanguage: targetLang, uiLocale: localeCode, isDemo: isDemoActive))
    }

    private func applyDraft(_ draft: OtpVaultAiIncidentDraft) {
        let codes = protectedCodesForSelected
        let subjRed = OtpVaultAiDecoderEngine.redactOtpCodes(in: draft.subject, codes: codes)
        let bodyRed = OtpVaultAiDecoderEngine.redactOtpCodes(in: draft.body, codes: codes)
        let btSubjRed = OtpVaultAiDecoderEngine.redactOtpCodes(in: draft.backTranslationSubject, codes: codes)
        let btBodyRed = OtpVaultAiDecoderEngine.redactOtpCodes(in: draft.backTranslation, codes: codes)

        autoRedactedCount = draft.factGuard.redactedAttemptCount + subjRed.redactedCount + bodyRed.redactedCount
        incidentDraft = draft
        editedRecipient = draft.recipientAddress
        editedSubject = subjRed.sanitized
        editedBody = bodyRed.sanitized
        backTranslatedSubject = btSubjRed.sanitized
        backTranslatedBody = btBodyRed.sanitized
    }

    private func enforceZeroLeakOnEdits(subject: String, body: String) {
        let codes = protectedCodesForSelected
        guard !codes.isEmpty else { return }
        let subjRed = OtpVaultAiDecoderEngine.redactOtpCodes(in: subject, codes: codes)
        let bodyRed = OtpVaultAiDecoderEngine.redactOtpCodes(in: body, codes: codes)
        let stripped = subjRed.redactedCount + bodyRed.redactedCount
        if stripped > 0 {
            autoRedactedCount += stripped
            if subjRed.redactedCount > 0 { editedSubject = subjRed.sanitized }
            if bodyRed.redactedCount > 0 { editedBody = bodyRed.sanitized }
            showToast(l("otp_ai.toast.redacted_guard"))
        }
    }

    private func syncBackTranslation() {
        backTranslateTask?.cancel()
        let codes = protectedCodesForSelected
        let cleanSubject = OtpVaultAiDecoderEngine.redactOtpCodes(in: editedSubject, codes: codes).sanitized
        let cleanBody = OtpVaultAiDecoderEngine.redactOtpCodes(in: editedBody, codes: codes).sanitized
        let uiLang = uiNativeLanguage

        backTranslateTask = Task { @MainActor in
            isSyncingBackTranslation = true
            defer { isSyncingBackTranslation = false }
            store.configureTranslationGlossaryForCurrentMode()
            let glossaryParams = OtpVaultAiDecoderEngine.glossaryParams(from: TranslationGlossaryStore.shared.enabledEntries)

            if isAiLive,
               let tr = try? await store.client.aiTranslateText(subject: cleanSubject, body: cleanBody, targetLanguage: uiLang.aiLanguageCode, tone: incidentMode.aiTone, glossary: glossaryParams), !Task.isCancelled {
                backTranslatedSubject = OtpVaultAiDecoderEngine.redactOtpCodes(in: tr.translatedSubject.isEmpty ? cleanSubject : tr.translatedSubject, codes: codes).sanitized
                backTranslatedBody = OtpVaultAiDecoderEngine.redactOtpCodes(in: tr.translatedBody.isEmpty ? cleanBody : tr.translatedBody, codes: codes).sanitized
                showToast(l("otp_ai.toast.back_synced")); return
            }
            if let msg = selectedMessage, let decode = decodeResult {
                let local = OtpVaultAiDecoderEngine.localIncidentDraft(message: msg, body: bodiesById[msg.id] ?? "", decodeResult: decode, mode: incidentMode, targetLanguage: incidentTargetLanguage, uiLocale: localeCode, isDemo: isDemoActive)
                backTranslatedSubject = local.backTranslationSubject
                backTranslatedBody = cleanBody == local.body ? local.backTranslation : "\(local.backTranslation)\n\n[\(cleanBody)]"
                showToast(l("otp_ai.toast.back_synced"))
            }
        }
    }

    private func copyBilingualRecord() {
        let md = OtpVaultAiDecoderEngine.exportBilingualMarkdown(
            decode: decodeResult, draft: incidentDraft, subject: editedSubject, body: editedBody,
            backTranslation: backTranslatedBody, codesToRedact: protectedCodesForSelected, localeCode: localeCode
        )
        NSPasteboard.general.clearContents(); NSPasteboard.general.setString(md, forType: .string)
        showToast(l("otp_ai.toast.copied"))
    }

    private func openSafeComposeDraft() {
        guard let msg = selectedMessage else { return }
        let codes = protectedCodesForSelected
        let bodyText = bodiesById[msg.id] ?? msg.snippet
        var rawRecipient = editedRecipient.trimmingCharacters(in: .whitespacesAndNewlines)
        var rawSubject = editedSubject
        var rawBody = editedBody

        if rawBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let activeDecode = decodeResult ?? OtpVaultAiDecoderEngine.localPreAssess(
                message: msg, body: bodyText, code: msg.otpCode, localeCode: localeCode,
                targetLanguage: decodeTargetLanguage, glossaryCount: TranslationGlossaryStore.shared.enabledCount, isDemo: isDemoActive
            )
            let fallbackDraft = OtpVaultAiDecoderEngine.localIncidentDraft(
                message: msg, body: bodyText, decodeResult: activeDecode, mode: incidentMode,
                targetLanguage: incidentTargetLanguage, uiLocale: localeCode, isDemo: isDemoActive
            )
            if rawRecipient.isEmpty { rawRecipient = fallbackDraft.recipientAddress }
            if rawSubject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { rawSubject = fallbackDraft.subject }
            rawBody = fallbackDraft.body
        }

        let safeSubject = OtpVaultAiDecoderEngine.redactOtpCodes(in: rawSubject, codes: codes).sanitized
        let safeBody = OtpVaultAiDecoderEngine.redactOtpCodes(in: rawBody, codes: codes).sanitized
        let accountId = store.accounts.contains(where: { $0.id == msg.accountId }) ? msg.accountId : store.preferredAccountId
        let bodyWithSignature = ComposeSignatureHelper.applyInitialSignature(body: safeBody, signature: store.signatureForAccount(id: accountId, context: .newMessage))
        store.composeState = ComposeDraftState(accountId: accountId, to: rawRecipient, cc: "", bcc: "", subject: safeSubject, body: bodyWithSignature, suggestedTranslateLanguage: incidentTargetLanguage)
        store.lastComposeError = nil; openWindow(id: "compose"); dismiss()
    }

    // MARK: - Small UI Helpers

    private func languageMenu(selection: Binding<TranslationTargetLanguage>, onSelect: @escaping () -> Void) -> some View {
        Menu {
            ForEach(TranslationTargetLanguage.allCases) { lang in
                Button(lang.nativeName) { selection.wrappedValue = lang; onSelect() }
            }
        } label: {
            HStack(spacing: 4) {
                Text(selection.wrappedValue.nativeName).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(palette.inkPrimary).lineLimit(1)
                Image(systemName: "chevron.down").font(.system(size: 8.5, weight: .semibold)).foregroundStyle(palette.inkTertiary)
            }
            .padding(.horizontal, 8).padding(.vertical, 4)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
        .menuStyle(.borderlessButton).fixedSize(horizontal: true, vertical: false)
    }

    private func factGuardBadge(_ guardReport: OtpSecurityFactGuard) -> some View {
        let fg: Color = !guardReport.otpLeakBlocked ? palette.accentDanger : (guardReport.passed ? palette.accentSuccess : palette.accentWarning)
        let bg: Color = !guardReport.otpLeakBlocked ? palette.accentDangerSoft : (guardReport.passed ? palette.accentSuccessSoft : palette.accentWarningSoft)
        let text: String = if !guardReport.otpLeakBlocked { l("otp_ai.guard.leak_alert") }
        else if guardReport.passed { lf("otp_ai.guard.passed", Int64(guardReport.preservedFactCount), Int64(guardReport.checkedFactCount)) }
        else { lf("otp_ai.guard.warn", Int64(guardReport.preservedFactCount), Int64(guardReport.checkedFactCount), guardReport.missingFacts.joined(separator: ", ")) }
        return pillBadge(text, fg: fg, bg: bg)
    }

    private func pillBadge(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text).font(.system(size: 10, weight: .semibold)).foregroundStyle(fg).lineLimit(1)
            .padding(.horizontal, 7).padding(.vertical, 2.5).background(Capsule().fill(bg)).fixedSize(horizontal: true, vertical: false)
    }

    private func riskColors(_ risk: OtpSecurityRiskLevel) -> (fg: Color, bg: Color) {
        switch risk {
        case .routine: (palette.accentSuccess, palette.accentSuccessSoft)
        case .elevated: (palette.accentWarning, palette.accentWarningSoft)
        case .highRisk: (palette.accentDanger, palette.accentDangerSoft)
        }
    }

    private func showToast(_ text: String) {
        toastTask?.cancel()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { transientToast = text }
        toastTask = Task {
            try? await Task.sleep(for: .seconds(2.4))
            guard !Task.isCancelled else { return }
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { transientToast = nil }
        }
    }
}
