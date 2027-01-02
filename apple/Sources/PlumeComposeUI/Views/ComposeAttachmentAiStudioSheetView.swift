import AppKit
import PlumeAppCore
import PlumeClient
import PlumeComposeKit
import PlumeModels
import SwiftUI

/// `760×580` Plume Atelier sheet for AI bilingual pre-send attachment auditing,
/// international filename normalization, per-file manifests, and verified cover-note insertion.
package struct ComposeAttachmentAiStudioSheetView: View {
    private enum StudioTab: String, CaseIterable, Identifiable {
        case coverNote, manifest, findings
        var id: String { rawValue }
    }

    package let store: AppStore?
    package let attachments: [ComposeAttachment]
    package let composeSubject: String
    package let composeBody: String
    package let auditReport: ComposeAttachmentAiAuditReport
    package let securityContext: ComposeAttachmentAiSecurityContext
    package let localeCode: String
    package let isDemoActive: Bool
    package let onInsertCoverNote: ((String) -> Void)?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var selectedTab: StudioTab = .coverNote
    @State private var targetChoice: ComposeAttachmentAiTargetLanguage = .auto
    @State private var selectedTone: ComposeAttachmentAiTone = .executive
    @State private var glossaryLockEnabled: Bool = true
    @State private var result: ComposeAttachmentAiStudioResult? = nil
    @State private var editedCoverNoteTarget: String = ""
    @State private var editedBackTranslation: String = ""
    @State private var streamingReasoning: String = ""
    @State private var isReasoningExpanded: Bool = false
    @State private var isStreaming: Bool = false
    @State private var isBackTranslating: Bool = false
    @State private var activeStreamId: String? = nil
    @State private var errorMessage: String? = nil
    @State private var copiedFeedback: Bool = false
    @State private var generationTask: Task<Void, Never>? = nil
    @State private var copyTask: Task<Void, Never>? = nil

    package init(
        store: AppStore?, attachments: [ComposeAttachment], composeSubject: String, composeBody: String,
        auditReport: ComposeAttachmentAiAuditReport, securityContext: ComposeAttachmentAiSecurityContext,
        localeCode: String, isDemoActive: Bool, onInsertCoverNote: ((String) -> Void)?
    ) {
        self.store = store; self.attachments = attachments; self.composeSubject = composeSubject
        self.composeBody = composeBody; self.auditReport = auditReport; self.securityContext = securityContext
        self.localeCode = localeCode; self.isDemoActive = isDemoActive; self.onInsertCoverNote = onInsertCoverNote
    }

    private var isAiEnabled: Bool { store?.settings.ai.enabled ?? false }
    private var isLocalEndpoint: Bool { store?.settings.ai.isLocalEndpoint ?? false }
    private var endpointHost: String { store?.settings.ai.endpointDisplayHost ?? "AI" }
    private var isCloudBlockedByPrivacy: Bool { (store?.composeTranslateLocalOnly ?? false) && isAiEnabled && !isLocalEndpoint }
    private var recommendedTarget: TranslationTargetLanguage { TranslationTargetLanguage.from(code: auditReport.recommendedTargetLanguage) }
    private var resolvedTarget: TranslationTargetLanguage { targetChoice.resolvedTarget(recommended: recommendedTarget) }
    private var liveFactGuard: ComposeAttachmentAiFactGuard {
        ComposeAttachmentAiAuditorEngine.verifyFactGuard(
            attachments: attachments, coverNote: editedCoverNoteTarget, fileBriefs: result?.fileBriefs ?? []
        )
    }

    private func l(_ key: String) -> String { ComposeAttachmentAiAuditorL10n.string(key, localeCode: localeCode) }
    private func lf(_ key: String, _ args: CVarArg...) -> String {
        String(format: l(key), locale: Locale(identifier: localeCode), arguments: args)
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
                    reasoningDisclosure
                    tabPickerRow
                    activeTabContent
                }
                .padding(PlumeMetrics.space4)
            }
            .background(palette.canvasDetail)
            SettingsFooterBar { footerContent }
        }
        .frame(width: 760, height: 580)
        .background(palette.canvasDetail)
        .task {
            TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
            triggerGeneration(forceRefresh: false)
        }
        .onChange(of: targetChoice) { _, _ in triggerGeneration(forceRefresh: false) }
        .onChange(of: selectedTone) { _, _ in triggerGeneration(forceRefresh: false) }
        .onChange(of: glossaryLockEnabled) { _, _ in triggerGeneration(forceRefresh: false) }
        .onDisappear { cancelStreaming(); copyTask?.cancel(); copyTask = nil }
    }

    // MARK: - Header & Controls

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space2 + 2) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.24), lineWidth: 1)
                Image(systemName: "doc.badge.gearshape").font(.system(size: 13.5, weight: .semibold)).foregroundStyle(palette.accentAi)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(l("attach_ai.sheet.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary).lineLimit(1)
                    readinessPill
                }
                Text(l("attach_ai.sheet.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }
            Spacer(minLength: PlumeMetrics.space2)
            provenancePill
            Button(l("attach_ai.sheet.done")) { dismiss() }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true)).focusEffectDisabled()
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space3).background(palette.canvasList)
    }

    private var readinessPill: some View {
        let fg: Color = switch auditReport.status {
        case .ready: palette.accentSuccess; case .polishRecommended: palette.accentWarning; case .actionRequired: palette.accentDanger
        }
        let bg: Color = switch auditReport.status {
        case .ready: palette.accentSuccessSoft; case .polishRecommended: palette.accentWarningSoft; case .actionRequired: palette.accentDangerSoft
        }
        return pillBadge("\(auditReport.readinessScore)/100 · \(auditReport.statusBadge)", fg: fg, bg: bg)
    }

    @ViewBuilder
    private var provenancePill: some View {
        HStack(spacing: 4) {
            if result?.isFromCache == true {
                pillBadge(l("attach_ai.badge.cached"), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
            }
            if isAiEnabled && !isCloudBlockedByPrivacy {
                let text = isLocalEndpoint ? lf("attach_ai.badge.live_local_fmt", endpointHost) : lf("attach_ai.badge.live_cloud_fmt", endpointHost)
                pillBadge(text, fg: isLocalEndpoint ? palette.accentSuccess : palette.accentPrimary,
                          bg: isLocalEndpoint ? palette.accentSuccessSoft : palette.accentPrimarySoft)
            } else if isDemoActive {
                pillBadge(l("attach_ai.badge.demo"), fg: palette.accentAi, bg: palette.accentAiSoft)
            } else {
                pillBadge(l("attach_ai.badge.offline"), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
            }
        }
    }

    private var controlsBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Picker(l("attach_ai.sheet.target_lang"), selection: $targetChoice) {
                ForEach(ComposeAttachmentAiTargetLanguage.allCases) { opt in
                    Text(opt.localizedTitle(localeCode: localeCode)).tag(opt)
                }
            }
            .labelsHidden().frame(width: 145)

            if targetChoice == .auto {
                Text(lf("attach_ai.sheet.resolved_fmt", resolvedTarget.nativeName))
                    .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.accentPrimary)
                    .padding(.horizontal, 7).padding(.vertical, 3).background(Capsule().fill(palette.accentPrimarySoft))
            }

            Picker(l("attach_ai.sheet.tone"), selection: $selectedTone) {
                ForEach(ComposeAttachmentAiTone.allCases) { tone in
                    Text(tone.localizedTitle(localeCode: localeCode)).tag(tone)
                }
            }
            .labelsHidden().frame(width: 120)

            let glossaryCount = TranslationGlossaryStore.shared.enabledCount
            Toggle(glossaryCount > 0 ? lf("attach_ai.sheet.glossary_fmt", Int64(glossaryCount)) : l("attach_ai.sheet.glossary_toggle"),
                   isOn: $glossaryLockEnabled)
                .toggleStyle(.checkbox).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)

            Spacer(minLength: PlumeMetrics.space1)

            if isStreaming {
                Button { cancelStreaming() } label: {
                    HStack(spacing: 4) { ProgressView().controlSize(.mini); Text(l("attach_ai.sheet.cancel_stream")) }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            } else {
                Button { triggerGeneration(forceRefresh: true) } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "sparkles").font(.system(size: 10.5, weight: .semibold))
                        Text(l("attach_ai.sheet.regenerate"))
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .disabled(attachments.filter { $0.error == nil }.isEmpty)
            }
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space2 + 2).background(palette.canvasDetail)
    }

    // MARK: - Banners, Reasoning & Tabs

    @ViewBuilder
    private var statusBanners: some View {
        if isCloudBlockedByPrivacy {
            bannerView(icon: "lock.shield", tint: palette.accentWarning, bg: palette.accentWarningSoft,
                       title: l("attach_ai.banner.privacy_title"), subtitle: l("attach_ai.banner.privacy_subtitle"))
        } else if !isAiEnabled && !isDemoActive {
            bannerView(icon: "sparkles.rectangle.stack", tint: palette.accentWarning, bg: palette.accentWarningSoft,
                       title: l("attach_ai.banner.disabled_title"), subtitle: l("attach_ai.banner.disabled_subtitle"))
        }
        if let errorMessage, !errorMessage.isEmpty {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 11.5)).foregroundStyle(palette.accentWarning)
                Text(errorMessage).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(2)
                Spacer()
            }
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentWarningSoft))
        }
    }

    private func bannerView(icon: String, tint: Color, bg: Color, title: String, subtitle: String) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return HStack(spacing: PlumeMetrics.space3) {
            Image(systemName: icon).font(.system(size: 15, weight: .semibold)).foregroundStyle(tint)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).plumeFont(PlumeTypography.callout).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                Text(subtitle).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
            }
            Spacer(minLength: PlumeMetrics.space2)
            if store != nil {
                Button(l("attach_ai.banner.open_settings")) {
                    store?.selectedSettingsTab = .ai; dismiss(); openSettings()
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            }
        }
        .padding(PlumeMetrics.space3).background(shape.fill(bg.opacity(0.65))).overlay(shape.strokeBorder(tint.opacity(0.32), lineWidth: 1))
    }

    @ViewBuilder
    private var reasoningDisclosure: some View {
        let trace = streamingReasoning.isEmpty ? (result?.reasoningTrace ?? "") : streamingReasoning
        if !trace.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isStreaming {
            let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
            DisclosureGroup(isExpanded: $isReasoningExpanded) {
                Text(trace.isEmpty ? l("attach_ai.thinking.streaming") : trace)
                    .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                    .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 4)
            } label: {
                HStack(spacing: 6) {
                    if isStreaming { ProgressView().controlSize(.mini) }
                    else { Image(systemName: "brain.head.profile").font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.accentAi) }
                    Text(isStreaming ? l("attach_ai.thinking.streaming") : l("attach_ai.thinking.title"))
                        .plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                }
            }
            .padding(.horizontal, 10).padding(.vertical, 7)
            .background(shape.fill(palette.surfaceCard)).overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
    }

    private var tabPickerRow: some View {
        Picker("", selection: $selectedTab) {
            Text(l("attach_ai.tab.cover_note")).tag(StudioTab.coverNote)
            Text("\(l("attach_ai.tab.manifest")) (\(result?.fileBriefs.count ?? attachments.filter { $0.error == nil }.count))").tag(StudioTab.manifest)
            Text("\(l("attach_ai.tab.findings")) (\(auditReport.findings.count))").tag(StudioTab.findings)
        }
        .pickerStyle(.segmented)
    }

    @ViewBuilder
    private var activeTabContent: some View {
        switch selectedTab {
        case .coverNote: coverNoteDeck
        case .manifest: manifestListView
        case .findings: findingsListView
        }
    }

    // MARK: - Tab 1: Cover Note & Back-Translation

    private var coverNoteDeck: some View {
        let cardShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        let fgInfo = liveFactGuard
        return HStack(alignment: .top, spacing: PlumeMetrics.space3) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(l("attach_ai.cover.target_title")).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                    Spacer()
                    pillBadge(resolvedTarget.nativeName, fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                    Text(lf("attach_ai.cover.char_fmt", Int64(editedCoverNoteTarget.count))).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                }
                TextEditor(text: $editedCoverNoteTarget)
                    .font(PlumeTypography.body.font).foregroundStyle(palette.inkPrimary).scrollContentBackground(.hidden)
                    .padding(6).frame(minHeight: 200, maxHeight: 255)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
            .padding(PlumeMetrics.space3).frame(maxWidth: .infinity)
            .background(cardShape.fill(palette.surfaceCard)).overlay(cardShape.strokeBorder(palette.borderSubtle, lineWidth: 1))

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Image(systemName: "arrow.triangle.2.circlepath").font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.accentAi)
                    Text(l("attach_ai.cover.back_title")).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                    Spacer()
                    Button { Task { await refreshBackTranslation() } } label: {
                        HStack(spacing: 3) {
                            if isBackTranslating { ProgressView().controlSize(.mini) }
                            else { Image(systemName: "arrow.clockwise").font(.system(size: 10, weight: .semibold)) }
                            Text(l("attach_ai.cover.back_refresh"))
                        }
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    .disabled(isBackTranslating || editedCoverNoteTarget.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                factGuardPill(fgInfo)
                ScrollView(.vertical, showsIndicators: true) {
                    if isBackTranslating {
                        HStack(spacing: 6) {
                            ProgressView().controlSize(.mini)
                            Text(l("attach_ai.cover.back_loading")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading).padding(8)
                    } else {
                        Text(editedBackTranslation).plumeFont(PlumeTypography.body).foregroundStyle(palette.inkPrimary)
                            .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(8)
                    }
                }
                .frame(minHeight: 168, maxHeight: 222)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
            .padding(PlumeMetrics.space3).frame(maxWidth: .infinity)
            .background(cardShape.fill(palette.surfaceCard)).overlay(cardShape.strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
    }

    private func factGuardPill(_ info: ComposeAttachmentAiFactGuard) -> some View {
        let label: String = if !info.missingFilenames.isEmpty { lf("attach_ai.fact.missing_fmt", info.missingFilenames.joined(separator: ", ")) }
        else if !info.unmatchedNumbers.isEmpty { lf("attach_ai.fact.count_mismatch_fmt", Int64(info.referencedCount), Int64(info.expectedCount)) }
        else { lf("attach_ai.fact.verified_fmt", Int64(info.referencedCount), Int64(info.expectedCount)) }
        let fg = info.isVerified ? palette.accentSuccess : palette.accentWarning
        let bg = info.isVerified ? palette.accentSuccessSoft : palette.accentWarningSoft
        return HStack(spacing: 5) {
            Image(systemName: info.isVerified ? "checkmark.shield.fill" : "exclamationmark.shield.fill").font(.system(size: 10.5, weight: .semibold))
            Text(label).lineLimit(1).truncationMode(.tail)
        }
        .plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(fg)
        .padding(.horizontal, 8).padding(.vertical, 3.5).background(Capsule().fill(bg))
    }

    // MARK: - Tab 2: Per-File Manifest

    private var manifestListView: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            ForEach(result?.fileBriefs ?? []) { brief in manifestCard(brief) }
        }
    }

    private func manifestCard(_ brief: ComposeAttachmentAiFileBrief) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text(brief.originalFilename).plumeFont(PlumeTypography.callout).fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary).lineLimit(1).truncationMode(.middle)
                Text(brief.sizeDisplay).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                ForEach(brief.securityBadges, id: \.self) { pillBadge($0, fg: palette.accentPrimary, bg: palette.accentPrimarySoft) }
                Spacer(minLength: 0)
                if brief.hasRenameSuggestion {
                    Button(l("attach_ai.manifest.copy_name")) { copyTextToPasteboard(brief.suggestedInternationalFilename) }
                        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                }
            }
            if brief.hasRenameSuggestion {
                HStack(spacing: 6) {
                    Text(l("attach_ai.manifest.suggested_rename")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                    Text(brief.suggestedInternationalFilename).plumeFont(PlumeTypography.caption).fontWeight(.semibold)
                        .foregroundStyle(palette.accentAi).padding(.horizontal, 7).padding(.vertical, 2)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.accentAiSoft))
                }
            }
            Text("\(l("attach_ai.manifest.target_summary")): \(brief.targetSummary)").plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary)
            Text("\(l("attach_ai.manifest.back_summary")): \(brief.backTranslationSummary)").plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
        }
        .padding(PlumeMetrics.space3).background(shape.fill(palette.surfaceCard)).overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Tab 3: Pre-Send Audit Findings

    private var findingsListView: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            if auditReport.findings.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.seal.fill").font(.system(size: 16, weight: .semibold)).foregroundStyle(palette.accentSuccess)
                        Text(l("attach_ai.findings.empty_title")).plumeFont(PlumeTypography.callout).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                    }
                    Text(l("attach_ai.findings.empty_subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                }
                .padding(PlumeMetrics.space4).frame(maxWidth: .infinity, alignment: .leading)
                .background(shape.fill(palette.surfaceCard)).overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
            } else {
                ForEach(auditReport.findings) { findingCard($0) }
            }
        }
    }

    private func findingCard(_ finding: ComposeAttachmentAiFinding) -> some View {
        let sevColor: Color = switch finding.severity {
        case .high: palette.accentDanger; case .medium: palette.accentWarning; case .info: palette.accentPrimary
        }
        let sevBg: Color = switch finding.severity {
        case .high: palette.accentDangerSoft; case .medium: palette.accentWarningSoft; case .info: palette.accentPrimarySoft
        }
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: finding.kind.sfSymbol).font(.system(size: 12, weight: .semibold)).foregroundStyle(sevColor)
                Text(finding.title).plumeFont(PlumeTypography.callout).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                Spacer(minLength: 0)
                pillBadge(finding.severity.localizedTitle(localeCode: localeCode), fg: sevColor, bg: sevBg)
                pillBadge(finding.kind.localizedTitle(localeCode: localeCode), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
            }
            Text(finding.detail).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
            Text("\(l("attach_ai.findings.fix_prefix"))\(finding.suggestedFix)").plumeFont(PlumeTypography.caption).fontWeight(.medium).foregroundStyle(palette.accentPrimary)
        }
        .padding(PlumeMetrics.space3).background(shape.fill(palette.surfaceCard)).overlay(shape.strokeBorder(sevColor.opacity(0.28), lineWidth: 1))
    }

    // MARK: - Footer

    private var footerContent: some View {
        let canInsert = !editedCoverNoteTarget.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && onInsertCoverNote != nil
        let canCopy = !editedCoverNoteTarget.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return HStack(spacing: PlumeMetrics.space2) {
            if copiedFeedback {
                Label(l("attach_ai.footer.copied"), systemImage: "checkmark.circle.fill").plumeFont(PlumeTypography.caption).foregroundStyle(palette.accentSuccess)
            }
            Spacer(minLength: PlumeMetrics.space1)
            Button(l("attach_ai.footer.copy_markdown")) {
                guard let current = currentEditableResult() else { return }
                copyTextToPasteboard(ComposeAttachmentAiAuditorEngine.formatMarkdownManifest(result: current, localeCode: localeCode))
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: false)).disabled(!canCopy)

            Button(l("attach_ai.footer.copy_target")) { copyTextToPasteboard(editedCoverNoteTarget) }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: false)).disabled(!canCopy)

            Button(l("attach_ai.footer.insert_bilingual")) {
                let target = editedCoverNoteTarget.trimmingCharacters(in: .whitespacesAndNewlines)
                let back = editedBackTranslation.trimmingCharacters(in: .whitespacesAndNewlines)
                onInsertCoverNote?(back.isEmpty || back == target ? target : "\(target)\n\n---\n\n\(back)")
                dismiss()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: false)).disabled(!canInsert)

            Button {
                onInsertCoverNote?(editedCoverNoteTarget.trimmingCharacters(in: .whitespacesAndNewlines))
                dismiss()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "checkmark.circle.fill").font(.system(size: 11.5, weight: .semibold))
                    Text(l("attach_ai.footer.insert_target"))
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: false)).disabled(!canInsert)
        }
    }

    // MARK: - Live AI Streaming & Fallback Orchestration

    private func triggerGeneration(forceRefresh: Bool) {
        cancelStreaming()
        generationTask = Task { await runGeneration(forceRefresh: forceRefresh) }
    }

    @MainActor
    private func runGeneration(forceRefresh: Bool) async {
        errorMessage = nil
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
        let glossaryEntries = glossaryLockEnabled ? TranslationGlossaryStore.shared.enabledEntries : []
        let glossaryParams = glossaryLockEnabled ? TranslationGlossaryStore.shared.rpcGlossaryParams : []
        let glossaryFp = glossaryLockEnabled ? TranslationGlossaryStore.shared.glossaryFingerprint : "unlocked"
        let target = resolvedTarget; let tone = selectedTone

        let baseline = ComposeAttachmentAiAuditorEngine.buildFallbackResult(
            attachments: attachments, composeSubject: composeSubject, composeBody: composeBody,
            targetLanguage: target, tone: tone, glossaryCount: glossaryEntries.count,
            securityContext: securityContext, uiLocale: localeCode, isDemoFallback: true
        )
        if result == nil { applyStudioResult(baseline) }

        guard let store, isAiEnabled, !isCloudBlockedByPrivacy else {
            applyStudioResult(baseline); return
        }

        let cacheKey = ComposeAttachmentAiAuditorEngine.cacheKey(
            attachments: attachments, subject: composeSubject, body: composeBody,
            targetLanguage: target, tone: tone, glossaryFingerprint: glossaryFp, uiLocale: localeCode
        )
        if !forceRefresh, !isDemoActive,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           let cached = ComposeAttachmentAiAuditorEngine.decodeCacheEnvelope(from: cachedJson) {
            guard !Task.isCancelled else { return }
            applyStudioResult(cached); return
        }

        isStreaming = true; streamingReasoning = ""
        defer { isStreaming = false; activeStreamId = nil }

        let prompt = ComposeAttachmentAiAuditorEngine.buildStudioPrompt(
            attachments: attachments, composeSubject: composeSubject, composeBody: composeBody,
            auditReport: auditReport, targetLanguage: target, tone: tone, glossary: glossaryEntries, uiLocale: localeCode
        )

        do {
            let rawOutput = try await runStreamingAuditPrompt(store: store, prompt: prompt, tone: tone)
            guard !Task.isCancelled else { return }
            var parsed = ComposeAttachmentAiAuditorEngine.parseStudioResponse(
                rawOutput, attachments: attachments, composeSubject: composeSubject, composeBody: composeBody,
                targetLanguage: target, tone: tone, glossaryCount: glossaryEntries.count,
                securityContext: securityContext, uiLocale: localeCode
            )
            if ComposeAttachmentAiAuditorEngine.extractJsonObjectString(
                from: ComposeAttachmentAiAuditorEngine.extractThinkingAndContent(from: rawOutput).content
            ) == nil, let tr = try? await store.client.aiCompleteText(
                system: "Compose Attachment AI Studio", prompt: prompt, scenario: "compose",
                outputLanguage: target.aiLanguageCode, responseFormat: "json",
                glossary: glossaryParams.isEmpty ? nil : glossaryParams
            ) {
                let trParsed = ComposeAttachmentAiAuditorEngine.parseStudioResponse(
                    tr.text, attachments: attachments, composeSubject: composeSubject, composeBody: composeBody,
                    targetLanguage: target, tone: tone, glossaryCount: glossaryEntries.count,
                    securityContext: securityContext, uiLocale: localeCode
                )
                parsed = ComposeAttachmentAiStudioResult(
                    targetLanguage: trParsed.targetLanguage, tone: trParsed.tone,
                    coverNoteTarget: trParsed.coverNoteTarget, coverNoteBackTranslation: trParsed.coverNoteBackTranslation,
                    fileBriefs: trParsed.fileBriefs, factGuard: trParsed.factGuard,
                    reasoningTrace: parsed.reasoningTrace ?? trParsed.reasoningTrace,
                    glossaryAppliedCount: glossaryEntries.count, isDemoFallback: false, isFromCache: false
                )
            }
            applyStudioResult(parsed)
            if !isDemoActive, let encoded = ComposeAttachmentAiAuditorEngine.encodeCacheEnvelope(parsed) {
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
        } catch {
            guard !Task.isCancelled else { return }
            applyStudioResult(baseline)
            if !(isDemoActive && AiBriefingHelper.isNotConfiguredError(error.localizedDescription)) {
                errorMessage = lf("attach_ai.error_fmt", error.localizedDescription)
            }
        }
    }

    private func runStreamingAuditPrompt(store: AppStore, prompt: String, tone: ComposeAttachmentAiTone) async throws -> String {
        let streamId = UUID().uuidString; activeStreamId = streamId
        let events = await store.client.subscribeEvents()
        let streamTask = Task { @MainActor () throws -> String in
            var rawBuffer = ""
            for await event in events {
                if Task.isCancelled { throw CancellationError() }
                switch event {
                case .aiStreamDelta(let sid, _, let kind, let delta) where sid == streamId && kind == "polish_text":
                    rawBuffer.append(delta)
                    if let trace = ComposeAttachmentAiAuditorEngine.extractThinkingAndContent(from: rawBuffer).thinking, !trace.isEmpty {
                        streamingReasoning = trace
                    }
                case .aiStreamCompleted(let sid, _, let kind, _, let draftResult) where sid == streamId && kind == "polish_text":
                    if let body = draftResult?.body, !body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return body }
                    return rawBuffer
                case .aiStreamError(let sid, _, let kind, let err, let canceled) where sid == streamId && kind == "polish_text":
                    if canceled { throw CancellationError() }
                    throw NSError(domain: "ComposeAttachmentAi", code: 1, userInfo: [NSLocalizedDescriptionKey: err])
                default: break
                }
            }
            return rawBuffer
        }
        do {
            let res = try await store.client.aiPolishTextStream(subject: "", body: prompt, style: tone.polishStyle, includeSubject: false, streamId: streamId)
            if res.streamId != streamId { activeStreamId = res.streamId }
            return try await streamTask.value
        } catch { streamTask.cancel(); throw error }
    }

    @MainActor
    private func refreshBackTranslation() async {
        let targetText = editedCoverNoteTarget.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !targetText.isEmpty, !isBackTranslating else { return }
        let uiLang: TranslationTargetLanguage = AppLanguage.from(code: localeCode) == .zhHans ? .zhHans : .en
        if resolvedTarget == uiLang { editedBackTranslation = targetText; return }
        isBackTranslating = true; defer { isBackTranslating = false }

        guard let store, isAiEnabled, !isCloudBlockedByPrivacy else {
            editedBackTranslation = ComposeAttachmentAiAuditorEngine.buildFallbackResult(
                attachments: attachments, composeSubject: composeSubject, composeBody: composeBody,
                targetLanguage: resolvedTarget, tone: selectedTone, glossaryCount: 0,
                securityContext: securityContext, uiLocale: localeCode, isDemoFallback: true
            ).coverNoteBackTranslation
            return
        }
        let glossaryParams = glossaryLockEnabled ? TranslationGlossaryStore.shared.rpcGlossaryParams : []
        if let res = try? await store.client.aiTranslateText(
            subject: "", body: targetText, targetLanguage: uiLang.aiLanguageCode,
            tone: "literal", glossary: glossaryParams.isEmpty ? nil : glossaryParams
        ) {
            let trimmed = res.translatedBody.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { editedBackTranslation = trimmed }
        }
    }

    private func cancelStreaming() {
        generationTask?.cancel(); generationTask = nil
        if let sid = activeStreamId, let client = store?.client {
            activeStreamId = nil
            Task { _ = try? await client.aiCancelStream(streamId: sid) }
        }
        isStreaming = false
    }

    private func applyStudioResult(_ value: ComposeAttachmentAiStudioResult) {
        result = value; editedCoverNoteTarget = value.coverNoteTarget; editedBackTranslation = value.coverNoteBackTranslation
        if let trace = value.reasoningTrace, !trace.isEmpty { streamingReasoning = trace }
    }

    private func currentEditableResult() -> ComposeAttachmentAiStudioResult? {
        guard var current = result else { return nil }
        current.coverNoteTarget = editedCoverNoteTarget; current.coverNoteBackTranslation = editedBackTranslation
        return current
    }

    private func copyTextToPasteboard(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let pb = NSPasteboard.general; pb.clearContents(); pb.setString(trimmed, forType: .string)
        copiedFeedback = true; copyTask?.cancel()
        copyTask = Task { try? await Task.sleep(for: .seconds(2)); if !Task.isCancelled { copiedFeedback = false } }
    }

    private func pillBadge(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(fg)
            .padding(.horizontal, 7.5).padding(.vertical, 2.5).background(Capsule(style: .continuous).fill(bg))
            .lineLimit(1).fixedSize()
    }
}
