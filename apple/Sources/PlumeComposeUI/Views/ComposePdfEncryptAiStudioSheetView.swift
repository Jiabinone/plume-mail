import AppKit
import PlumeAppCore
import PlumeClient
import PlumeComposeKit
import PlumeModels
import SwiftUI

/// Plume Atelier studio sheet (`680×560` min) for encrypted PDF sensitivity & permission auditing,
/// 7-language cover-note generation with back-translation verification, and out-of-band passcode handover.
struct ComposePdfEncryptAiStudioSheetView: View {
    private enum StudioTab: String, CaseIterable, Identifiable {
        case audit, coverNote, handover
        var id: String { rawValue }
    }

    let store: AppStore?
    let pdfAttachments: [ComposeAttachment]
    let composeSubject: String
    let composeBody: String
    let recipientHint: String?
    let leakMatches: [PdfPasswordLeakMatch]
    let activePasswords: [(filename: String, password: String)]
    let activePasswordForSelected: String
    let localeCode: String
    let isDemoActive: Bool

    @Binding var selectedAttachmentId: UUID?
    @Binding var reports: [UUID: PdfEncryptAiHandoverReport]
    @Binding var targetLanguage: PdfEncryptTargetLanguage
    @Binding var register: PdfEncryptCoverNoteRegister
    @Binding var channel: PdfEncryptHandoverChannel
    @Binding var allowPrinting: Bool
    @Binding var allowCopying: Bool

    let isAuditing: Bool
    let errorMessage: String?

    let onRunAudit: (UUID) async -> Void
    let onApplyRecommendedPermissions: (Bool, Bool) -> Void
    let onGeneratePassphrase: () -> Void
    let onInsertCoverNote: ((String) -> Void)?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var selectedTab: StudioTab = .audit
    @State private var editedCoverNote: String = ""
    @State private var isBackTranslationExpanded: Bool = true
    @State private var revealHandoverPasscode: Bool = false
    @State private var permissionsAppliedFeedback: Bool = false
    @State private var copiedFeedbackText: String? = nil
    @State private var feedbackTask: Task<Void, Never>? = nil

    private var activeAttachment: ComposeAttachment? {
        if let selectedAttachmentId, let matched = pdfAttachments.first(where: { $0.id == selectedAttachmentId }) {
            return matched
        }
        return pdfAttachments.first
    }

    private var activeReport: PdfEncryptAiHandoverReport? {
        guard let id = activeAttachment?.id else { return nil }
        return reports[id]
    }

    private var isAiEnabled: Bool { store?.settings.ai.enabled ?? false }
    private var isLocalEndpoint: Bool { store?.settings.ai.isLocalEndpoint ?? false }
    private var endpointHost: String { store?.settings.ai.endpointDisplayHost ?? "AI" }
    private var isCloudBlockedByPrivacy: Bool { (store?.composeTranslateLocalOnly ?? false) && isAiEnabled && !isLocalEndpoint }

    private var liveZeroLeakCheck: PdfEncryptZeroLeakCheck {
        ComposePdfEncryptAiEngine.verifyZeroLeak(coverNote: editedCoverNote, activePasswords: activePasswords)
    }

    private func l(_ key: String) -> String { ComposePdfEncryptAiL10n.string(key, localeCode: localeCode) }
    private func lf(_ key: String, _ args: CVarArg...) -> String {
        let template = ComposePdfEncryptAiL10n.string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)
            controlsBar
            Divider().overlay(palette.borderSubtle)
            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    statusBanners
                    tabPickerRow
                    activeTabContent
                }
                .padding(PlumeMetrics.space4)
            }
            .background(palette.canvasDetail)
            SettingsFooterBar { footerContent }
        }
        .frame(minWidth: 680, idealWidth: 720, minHeight: 560, idealHeight: 590)
        .background(palette.canvasDetail)
        .task {
            TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
            if selectedAttachmentId == nil { selectedAttachmentId = pdfAttachments.first?.id }
            if let id = activeAttachment?.id, reports[id] == nil { await onRunAudit(id) }
            syncCoverNoteFromActiveReport()
        }
        .onChange(of: activeReport) { _, _ in syncCoverNoteFromActiveReport() }
        .onChange(of: selectedAttachmentId) { _, newId in
            if let newId, reports[newId] == nil { Task { await onRunAudit(newId) } }
            syncCoverNoteFromActiveReport()
        }
        .onChange(of: targetLanguage) { _, _ in triggerReaudit() }
        .onChange(of: register) { _, _ in triggerReaudit() }
        .onChange(of: channel) { _, _ in triggerReaudit() }
        .onDisappear { feedbackTask?.cancel(); feedbackTask = nil }
    }

    // MARK: - Header & Controls

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space2 + 2) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.24), lineWidth: 1)
                Image(systemName: "lock.shield.fill").font(.system(size: 13.5, weight: .semibold)).foregroundStyle(palette.accentAi)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(l("pdf_ai.studio.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary).lineLimit(1)
                    if let tier = activeReport?.sensitivityTier {
                        pillBadge(tier.localizedTitle(localeCode: localeCode), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                    }
                }
                Text(l("pdf_ai.studio.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)
            provenancePill

            Button(l("pdf_ai.studio.done")) { dismiss() }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .focusEffectDisabled()
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasList)
    }

    @ViewBuilder
    private var provenancePill: some View {
        if activeReport?.usedLiveAi == true && isAiEnabled && !isCloudBlockedByPrivacy {
            let text = isLocalEndpoint ? lf("pdf_ai.provenance.local", endpointHost) : lf("pdf_ai.provenance.ai", endpointHost)
            pillBadge(text, fg: isLocalEndpoint ? palette.accentSuccess : palette.accentPrimary,
                      bg: isLocalEndpoint ? palette.accentSuccessSoft : palette.accentPrimarySoft)
        } else if isDemoActive {
            pillBadge(l("pdf_ai.provenance.demo"), fg: palette.accentAi, bg: palette.accentAiSoft)
        } else {
            pillBadge(l("pdf_ai.provenance.offline"), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
        }
    }

    private var controlsBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            if pdfAttachments.count > 1 {
                Picker(l("pdf_ai.studio.attachment_picker"), selection: Binding(
                    get: { activeAttachment?.id ?? pdfAttachments.first?.id ?? UUID() },
                    set: { selectedAttachmentId = $0 }
                )) {
                    ForEach(pdfAttachments) { att in Text(att.filename).tag(att.id) }
                }
                .labelsHidden().frame(maxWidth: 185)
            } else if let only = activeAttachment {
                HStack(spacing: 5) {
                    Image(systemName: "doc.richtext").font(.system(size: 11)).foregroundStyle(palette.accentPrimary)
                    Text(only.filename).plumeFont(PlumeTypography.caption).fontWeight(.medium)
                        .foregroundStyle(palette.inkPrimary).lineLimit(1).truncationMode(.middle)
                }
                .frame(maxWidth: 195, alignment: .leading)
            }

            Picker(l("pdf_ai.studio.target_lang"), selection: $targetLanguage) {
                ForEach(PdfEncryptTargetLanguage.allCases) { opt in Text(opt.nativeName).tag(opt) }
            }
            .labelsHidden().frame(width: 118)

            Picker(l("pdf_ai.studio.register_picker"), selection: $register) {
                ForEach(PdfEncryptCoverNoteRegister.allCases) { reg in Text(reg.localizedTitle(localeCode: localeCode)).tag(reg) }
            }
            .labelsHidden().frame(width: 128)

            Spacer(minLength: PlumeMetrics.space1)

            if let id = activeAttachment?.id {
                Button { Task { await onRunAudit(id) } } label: {
                    HStack(spacing: 4) {
                        if isAuditing { ProgressView().controlSize(.mini) }
                        else { Image(systemName: "sparkles").font(.system(size: 10.5, weight: .semibold)) }
                        Text(l(isAuditing ? "pdf_ai.studio.auditing" : "pdf_ai.studio.reaudit"))
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .disabled(isAuditing)
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.canvasDetail)
    }

    // MARK: - Banners & Tabs

    @ViewBuilder
    private var statusBanners: some View {
        if !leakMatches.isEmpty {
            bannerView(
                icon: "exclamationmark.shield.fill", tint: palette.accentDanger, bg: palette.accentDangerSoft,
                title: ComposePdfEncryptAiL10n.format("pdf_ai.guard.draft_leak_warning", localeCode: localeCode, Int64(leakMatches.count)),
                subtitle: ComposePdfEncryptPopoverView.leakBannerText(matches: leakMatches, localeCode: localeCode)
            )
        }
        if isCloudBlockedByPrivacy {
            bannerView(icon: "lock.shield", tint: palette.accentWarning, bg: palette.accentWarningSoft,
                       title: l("pdf_ai.banner.privacy_title"), subtitle: l("pdf_ai.banner.privacy_subtitle"))
        } else if !isAiEnabled && !isDemoActive {
            bannerView(icon: "sparkles.rectangle.stack", tint: palette.accentWarning, bg: palette.accentWarningSoft,
                       title: l("pdf_ai.banner.disabled_title"), subtitle: l("pdf_ai.banner.disabled_subtitle"))
        }
        if let errorMessage, !errorMessage.isEmpty {
            bannerView(icon: "exclamationmark.triangle.fill", tint: palette.accentWarning, bg: palette.accentWarningSoft,
                       title: errorMessage, subtitle: nil)
        }
    }

    private var tabPickerRow: some View {
        HStack(spacing: 6) {
            tabPill(.audit, icon: "shield.lefthalf.filled", title: l("pdf_ai.tab.audit"))
            tabPill(.coverNote, icon: "character.bubble", title: l("pdf_ai.tab.cover_note"))
            tabPill(.handover, icon: "key.radiowaves.forward", title: l("pdf_ai.tab.handover"))
            Spacer(minLength: 0)
        }
    }

    private func tabPill(_ tab: StudioTab, icon: String, title: String) -> some View {
        let selected = selectedTab == tab
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { selectedTab = tab }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 10.5, weight: .semibold))
                Text(title).plumeFont(PlumeTypography.caption).fontWeight(selected ? .semibold : .medium)
            }
            .foregroundStyle(selected ? palette.accentPrimary : palette.inkSecondary)
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(shape.fill(selected ? palette.accentPrimarySoft : palette.surfaceCard))
            .overlay(shape.strokeBorder(selected ? palette.accentPrimary.opacity(0.35) : palette.borderSubtle, lineWidth: 1))
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
        .focusEffectDisabled()
    }

    @ViewBuilder
    private var activeTabContent: some View {
        if let report = activeReport {
            switch selectedTab {
            case .audit: auditTabView(report)
            case .coverNote: coverNoteTabView(report)
            case .handover: handoverTabView(report)
            }
        } else {
            ProgressView().frame(maxWidth: .infinity, minHeight: 160)
        }
    }

    // MARK: - Tab 1: Sensitivity & Permission Audit

    private func auditTabView(_ report: PdfEncryptAiHandoverReport) -> some View {
        let cardShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        let aligned = allowPrinting == report.recommendedAllowPrinting && allowCopying == report.recommendedAllowCopying

        return VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                HStack(spacing: 8) {
                    Image(systemName: report.sensitivityTier.sfSymbol).font(.system(size: 13, weight: .semibold)).foregroundStyle(palette.accentPrimary)
                    Text(l("pdf_ai.audit.classification")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                    Spacer(minLength: 4)
                    pillBadge(
                        ComposePdfEncryptAiL10n.format("pdf_ai.audit.risk_score_fmt", localeCode: localeCode, Int64(report.riskScore)),
                        fg: report.riskScore >= 80 ? palette.accentDanger : palette.accentWarning,
                        bg: report.riskScore >= 80 ? palette.accentDangerSoft : palette.accentWarningSoft
                    )
                }
                Text(report.sensitivityTier.localizedTitle(localeCode: localeCode)).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                Text(report.riskSummary).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
                Text(l("pdf_ai.audit.zero_password_cloud_note"))
                    .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.accentSuccess)
                    .padding(8).frame(maxWidth: .infinity, alignment: .leading)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentSuccessSoft))
            }
            .padding(PlumeMetrics.space3).background(cardShape.fill(palette.surfaceCard)).overlay(cardShape.strokeBorder(palette.borderSubtle, lineWidth: 1))

            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                HStack {
                    Text(l("pdf_ai.audit.permissions_title")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                    Spacer(minLength: 4)
                    if aligned { pillBadge(l("pdf_ai.audit.permissions_aligned"), fg: palette.accentSuccess, bg: palette.accentSuccessSoft) }
                }
                HStack(spacing: PlumeMetrics.space3) {
                    permissionSummaryBox(title: l("pdf_ai.audit.current_label"), allowPrinting: allowPrinting, allowCopying: allowCopying, highlight: false)
                    permissionSummaryBox(title: l("pdf_ai.audit.recommended_label"), allowPrinting: report.recommendedAllowPrinting, allowCopying: report.recommendedAllowCopying, highlight: true)
                }
                Text(report.policyRationale).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
                HStack {
                    Spacer(minLength: 0)
                    Button {
                        allowPrinting = report.recommendedAllowPrinting
                        allowCopying = report.recommendedAllowCopying
                        onApplyRecommendedPermissions(report.recommendedAllowPrinting, report.recommendedAllowCopying)
                        permissionsAppliedFeedback = true
                        showToast(l("pdf_ai.feedback.permissions_updated"))
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: permissionsAppliedFeedback || aligned ? "checkmark.shield.fill" : "slider.horizontal.3").font(.system(size: 11, weight: .semibold))
                            Text(l(permissionsAppliedFeedback ? "pdf_ai.audit.permissions_applied" : "pdf_ai.audit.apply_permissions"))
                        }
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: aligned ? .secondary : .primary, compact: true))
                    .disabled(aligned && permissionsAppliedFeedback)
                }
            }
            .padding(PlumeMetrics.space3).background(cardShape.fill(palette.surfaceCard)).overlay(cardShape.strokeBorder(palette.borderSubtle, lineWidth: 1))

            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                Text(l("pdf_ai.audit.checklist_title")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                ForEach(Array(report.securityChecklist.enumerated()), id: \.offset) { _, item in
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: "checkmark.circle.fill").font(.system(size: 10.5)).foregroundStyle(palette.accentSuccess).padding(.top, 2)
                        Text(item).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .padding(PlumeMetrics.space3).frame(maxWidth: .infinity, alignment: .leading)
            .background(cardShape.fill(palette.surfaceCard)).overlay(cardShape.strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
    }

    private func permissionSummaryBox(title: String, allowPrinting: Bool, allowCopying: Bool, highlight: Bool) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return VStack(alignment: .leading, spacing: 4) {
            Text(title).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(highlight ? palette.accentPrimary : palette.inkSecondary)
            Text(l(allowPrinting ? "pdf_ai.audit.print_allow" : "pdf_ai.audit.print_lock")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary)
            Text(l(allowCopying ? "pdf_ai.audit.copy_allow" : "pdf_ai.audit.copy_lock")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary)
        }
        .padding(8).frame(maxWidth: .infinity, alignment: .leading)
        .background(shape.fill(highlight ? palette.accentPrimarySoft.opacity(0.45) : palette.surfaceSubtle))
        .overlay(shape.strokeBorder(highlight ? palette.accentPrimary.opacity(0.28) : palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Tab 2: Bilingual Cover-Note

    private func coverNoteTabView(_ report: PdfEncryptAiHandoverReport) -> some View {
        let cardShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        let guardResult = liveZeroLeakCheck

        return VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            HStack(spacing: 8) {
                Image(systemName: guardResult.passed ? "checkmark.shield.fill" : "exclamationmark.triangle.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(guardResult.passed ? palette.accentSuccess : palette.accentWarning)
                VStack(alignment: .leading, spacing: 2) {
                    Text(l(guardResult.passed ? "pdf_ai.guard.verified" : "pdf_ai.guard.sanitized"))
                        .plumeFont(PlumeTypography.caption).fontWeight(.semibold)
                        .foregroundStyle(guardResult.passed ? palette.accentSuccess : palette.accentWarning)
                    Text(guardResult.passed ? l("pdf_ai.guard.detail_clean")
                         : ComposePdfEncryptAiL10n.format("pdf_ai.guard.detail_flagged", localeCode: localeCode, Int64(guardResult.flaggedFragments.count)))
                        .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                }
                Spacer(minLength: 0)
            }
            .padding(PlumeMetrics.space2 + 2)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(guardResult.passed ? palette.accentSuccessSoft : palette.accentWarningSoft))

            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                HStack {
                    Text(l("pdf_ai.cover.header")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                    Spacer(minLength: 4)
                    pillBadge(lf("pdf_ai.cover.target_lang_fmt", report.targetLanguage.nativeName), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                }

                TextEditor(text: $editedCoverNote)
                    .font(.system(size: 12.5)).scrollContentBackground(.hidden).padding(8)
                    .frame(minHeight: 92, maxHeight: 132)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))

                DisclosureGroup(isExpanded: $isBackTranslationExpanded) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(l("pdf_ai.cover.back_title")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkSecondary)
                        Text(report.coverNoteBackTranslation).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary)
                            .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(8).frame(maxWidth: .infinity, alignment: .leading)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle.opacity(0.65)))
                    .padding(.top, 4)
                } label: {
                    Text(l("pdf_ai.cover.back_toggle")).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                }

                HStack(spacing: 6) {
                    Text(l("pdf_ai.cover.glossary_title")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkSecondary)
                    if report.glossaryTermsApplied.isEmpty {
                        Text(l("pdf_ai.cover.glossary_empty")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                    } else {
                        ForEach(report.glossaryTermsApplied, id: \.self) { term in
                            pillBadge(term, fg: palette.accentAi, bg: palette.accentAiSoft)
                        }
                    }
                    Spacer(minLength: 0)
                }
            }
            .padding(PlumeMetrics.space3).background(cardShape.fill(palette.surfaceCard)).overlay(cardShape.strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
    }

    // MARK: - Tab 3: Out-of-Band Passcode Handover

    private func handoverTabView(_ report: PdfEncryptAiHandoverReport) -> some View {
        let cardShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        let hasPassword = !activePasswordForSelected.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let missingPlaceholder = l("pdf_ai.handover.missing_placeholder")
        let renderedTarget = ComposePdfEncryptAiEngine.renderHandoverMessage(
            template: report.handoverTargetTemplate, password: activePasswordForSelected,
            masked: !revealHandoverPasscode, missingPasswordPlaceholder: missingPlaceholder
        )
        let renderedBack = ComposePdfEncryptAiEngine.renderHandoverMessage(
            template: report.handoverBackTranslation, password: activePasswordForSelected,
            masked: !revealHandoverPasscode, missingPasswordPlaceholder: missingPlaceholder
        )

        return VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                Text(l("pdf_ai.handover.channel_title")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                HStack(spacing: 6) {
                    ForEach(PdfEncryptHandoverChannel.allCases) { ch in
                        let selected = channel == ch
                        let pillShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        Button {
                            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { channel = ch }
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: ch.sfSymbol).font(.system(size: 10.5, weight: .semibold))
                                Text(ch.localizedTitle(localeCode: localeCode)).plumeFont(PlumeTypography.caption).fontWeight(selected ? .semibold : .medium)
                            }
                            .foregroundStyle(selected ? palette.accentPrimary : palette.inkSecondary)
                            .padding(.horizontal, 9).padding(.vertical, 5)
                            .background(pillShape.fill(selected ? palette.accentPrimarySoft : palette.surfaceSubtle))
                            .overlay(pillShape.strokeBorder(selected ? palette.accentPrimary.opacity(0.35) : palette.borderSubtle, lineWidth: 1))
                        }
                        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96)).focusEffectDisabled()
                    }
                    Spacer(minLength: 0)
                }
                HStack(spacing: 6) {
                    Image(systemName: "clock.badge.checkmark").font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.accentPrimary)
                    Text("\(l("pdf_ai.handover.expiry_label")): \(channel.expiryHint(localeCode: localeCode))")
                        .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                }
            }
            .padding(PlumeMetrics.space3).background(cardShape.fill(palette.surfaceCard)).overlay(cardShape.strokeBorder(palette.borderSubtle, lineWidth: 1))

            HStack(spacing: 8) {
                Image(systemName: hasPassword ? "key.fill" : "exclamationmark.circle")
                    .font(.system(size: 11.5, weight: .semibold)).foregroundStyle(hasPassword ? palette.accentSuccess : palette.accentWarning)
                Text(l(hasPassword ? "pdf_ai.handover.password_status_set" : "pdf_ai.handover.password_status_missing"))
                    .plumeFont(PlumeTypography.timestamp).foregroundStyle(hasPassword ? palette.accentSuccess : palette.accentWarning)
                Spacer(minLength: 4)
                if !hasPassword {
                    Button(l("pdf_ai.handover.generate_passphrase")) { onGeneratePassphrase() }
                        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                } else {
                    Button { revealHandoverPasscode.toggle() } label: {
                        HStack(spacing: 4) {
                            Image(systemName: revealHandoverPasscode ? "eye.slash" : "eye").font(.system(size: 10.5))
                            Text(l(revealHandoverPasscode ? "pdf_ai.handover.hide_password" : "pdf_ai.handover.reveal_password"))
                        }
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                }
            }
            .padding(PlumeMetrics.space2 + 2)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(hasPassword ? palette.accentSuccessSoft : palette.accentWarningSoft))

            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                Text(l("pdf_ai.handover.target_preview")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.accentPrimary)
                Text(renderedTarget).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkPrimary).textSelection(.enabled)
                    .padding(10).frame(maxWidth: .infinity, alignment: .leading)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))

                Text(l("pdf_ai.handover.back_preview")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkSecondary)
                Text(renderedBack).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).textSelection(.enabled)
                    .padding(10).frame(maxWidth: .infinity, alignment: .leading)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle.opacity(0.65)))
            }
            .padding(PlumeMetrics.space3).background(cardShape.fill(palette.surfaceCard)).overlay(cardShape.strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
    }

    // MARK: - Footer & Helpers

    private var footerContent: some View {
        let safeCover = liveZeroLeakCheck.sanitizedCoverNote.trimmingCharacters(in: .whitespacesAndNewlines)
        let canInsert = !safeCover.isEmpty && onInsertCoverNote != nil

        return HStack(spacing: PlumeMetrics.space2) {
            if let copiedFeedbackText {
                Label(copiedFeedbackText, systemImage: "checkmark.circle.fill")
                    .plumeFont(PlumeTypography.caption).foregroundStyle(palette.accentSuccess)
            }
            Spacer(minLength: PlumeMetrics.space1)
            if let report = activeReport {
                Button(l("pdf_ai.handover.copy_message")) {
                    let msg = ComposePdfEncryptAiEngine.renderHandoverMessage(
                        template: report.handoverTargetTemplate, password: activePasswordForSelected,
                        masked: false, missingPasswordPlaceholder: l("pdf_ai.handover.missing_placeholder")
                    )
                    copyToPasteboard(msg, feedback: l("pdf_ai.handover.copied_message"))
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: false))
            }
            Button(l("pdf_ai.cover.copy")) { copyToPasteboard(safeCover, feedback: l("pdf_ai.cover.copied")) }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: false))
                .disabled(safeCover.isEmpty)
            Button {
                onInsertCoverNote?(safeCover)
                showToast(l("pdf_ai.cover.inserted"))
                dismiss()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "checkmark.circle.fill").font(.system(size: 11.5, weight: .semibold))
                    Text(l("pdf_ai.cover.insert"))
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: false))
            .disabled(!canInsert)
        }
    }

    private func triggerReaudit() {
        guard let id = activeAttachment?.id else { return }
        Task { await onRunAudit(id) }
    }

    private func syncCoverNoteFromActiveReport() {
        if let report = activeReport { editedCoverNote = report.coverNoteTarget }
    }

    private func copyToPasteboard(_ text: String, feedback: String) {
        guard !text.isEmpty else { return }
        let pb = NSPasteboard.general; pb.clearContents(); pb.setString(text, forType: .string)
        showToast(feedback)
    }

    private func showToast(_ text: String) {
        copiedFeedbackText = text
        feedbackTask?.cancel()
        feedbackTask = Task {
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { copiedFeedbackText = nil }
        }
    }

    private func bannerView(icon: String, tint: Color, bg: Color, title: String, subtitle: String?) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return HStack(alignment: .top, spacing: PlumeMetrics.space2) {
            Image(systemName: icon).font(.system(size: 12, weight: .semibold)).foregroundStyle(tint).padding(.top, 1.5)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(tint)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(PlumeMetrics.space2 + 2).background(shape.fill(bg)).overlay(shape.strokeBorder(tint.opacity(0.32), lineWidth: 1))
    }

    private func pillBadge(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold)
            .foregroundStyle(fg).padding(.horizontal, 7).padding(.vertical, 2.5)
            .background(Capsule(style: .continuous).fill(bg)).lineLimit(1).fixedSize()
    }
}
