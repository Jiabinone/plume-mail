import AppKit
import PlumeAppCore
import PlumeComposeKit
import PlumeModels
import SwiftUI

/// Plume Atelier modal studio for executive brevity, cross-cultural diplomacy,
/// plain global clarity, and side-by-side bilingual parallel mirror rewriting.
package struct ComposeClarityAiRewriterSheetView: View {
    package let localeCode: String
    package let originalSubject: String
    package let originalEditableBody: String
    package let signature: String?
    package let isDemoMode: Bool
    package let isAiEnabled: Bool
    package let isLocalEndpoint: Bool
    package let endpointHost: String
    package let isCloudBlockedByPrivacy: Bool
    package let glossaryCount: Int
    package let canUndo: Bool
    package let onRunRewrite: @MainActor (ComposeClarityAiPreset, TranslationTargetLanguage, Bool) async throws -> (result: ComposeClarityAiRewriteResult, isCached: Bool)
    package let onRunBackTranslation: @MainActor (String, String, TranslationTargetLanguage) async throws -> String
    package let onApplyDraft: (String, String) -> Void
    package let onInsertBilingual: (String, String, String, TranslationTargetLanguage) -> Void
    package let onUndo: () -> Void
    package let onLoadDemoSample: (() -> (subject: String, body: String))?
    package let onOpenAiSettings: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var selectedPreset: ComposeClarityAiPreset = .executiveBluf
    @State private var targetLanguage: TranslationTargetLanguage
    @State private var activeSourceSubject: String
    @State private var activeSourceBody: String
    @State private var result: ComposeClarityAiRewriteResult? = nil
    @State private var editedSubject: String = ""
    @State private var editedBody: String = ""
    @State private var editedParallel: String = ""
    @State private var backTranslationText: String? = nil
    @State private var isFromCache: Bool = false
    @State private var isLoading: Bool = false
    @State private var isBackTranslating: Bool = false
    @State private var showParallelCard: Bool = true
    @State private var errorMessage: String? = nil
    @State private var copiedFeedback: Bool = false

    package init(
        localeCode: String,
        originalSubject: String,
        originalEditableBody: String,
        signature: String?,
        isDemoMode: Bool,
        isAiEnabled: Bool,
        isLocalEndpoint: Bool,
        endpointHost: String,
        isCloudBlockedByPrivacy: Bool,
        initialTargetLanguage: TranslationTargetLanguage,
        glossaryCount: Int,
        canUndo: Bool,
        onRunRewrite: @escaping @MainActor (ComposeClarityAiPreset, TranslationTargetLanguage, Bool) async throws -> (result: ComposeClarityAiRewriteResult, isCached: Bool),
        onRunBackTranslation: @escaping @MainActor (String, String, TranslationTargetLanguage) async throws -> String,
        onApplyDraft: @escaping (String, String) -> Void,
        onInsertBilingual: @escaping (String, String, String, TranslationTargetLanguage) -> Void,
        onUndo: @escaping () -> Void,
        onLoadDemoSample: (() -> (subject: String, body: String))? = nil,
        onOpenAiSettings: @escaping () -> Void
    ) {
        self.localeCode = localeCode
        self.originalSubject = originalSubject
        self.originalEditableBody = originalEditableBody
        self.signature = signature
        self.isDemoMode = isDemoMode
        self.isAiEnabled = isAiEnabled
        self.isLocalEndpoint = isLocalEndpoint
        self.endpointHost = endpointHost
        self.isCloudBlockedByPrivacy = isCloudBlockedByPrivacy
        self.glossaryCount = glossaryCount
        self.canUndo = canUndo
        self.onRunRewrite = onRunRewrite
        self.onRunBackTranslation = onRunBackTranslation
        self.onApplyDraft = onApplyDraft
        self.onInsertBilingual = onInsertBilingual
        self.onUndo = onUndo
        self.onLoadDemoSample = onLoadDemoSample
        self.onOpenAiSettings = onOpenAiSettings
        _targetLanguage = State(initialValue: initialTargetLanguage)
        _activeSourceSubject = State(initialValue: originalSubject)
        _activeSourceBody = State(initialValue: originalEditableBody)
    }

    private var hasDraftContent: Bool {
        !activeSourceSubject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !activeSourceBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var liveDelta: ComposeClarityAiDeltaMetrics {
        ComposeClarityAiEngine.computeDelta(
            originalSubject: activeSourceSubject, originalBody: activeSourceBody,
            rewrittenSubject: editedSubject, rewrittenBody: editedBody, signature: signature
        )
    }

    private var liveFactGuard: ComposeClarityAiFactGuard {
        ComposeClarityAiEngine.verifyFactGuard(
            source: [activeSourceSubject, activeSourceBody].joined(separator: "\n"),
            rewritten: [editedSubject, editedBody].joined(separator: "\n")
        )
    }

    private var needsCrossLangBackTranslation: Bool {
        let uiLang = TranslationTargetLanguage.from(code: localeCode)
        return targetLanguage != uiLang || !editedParallel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func l(_ key: String) -> String { ComposeClarityAiL10n.string(key, localeCode: localeCode) }
    private func lf(_ key: String, _ args: CVarArg...) -> String {
        ComposeClarityAiL10n.formatArgs(key, localeCode: localeCode, arguments: args)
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
                    if !hasDraftContent && !isDemoMode {
                        emptyDraftCard
                    } else if isLoading && result == nil {
                        loadingCard
                    } else if result != nil {
                        telemetryAndFactGuardStrip
                        editorCardsSection
                        insightsSection
                        bilingualAndBackTranslationCard
                    }
                }
                .padding(PlumeMetrics.space4)
            }
            .background(palette.canvasDetail)

            SettingsFooterBar { footerContent }
        }
        .frame(width: 820, height: 620)
        .background(palette.canvasDetail)
        .task { await runRewrite(forceRefresh: false) }
        .onChange(of: selectedPreset) { _, _ in Task { await runRewrite(forceRefresh: false) } }
        .onChange(of: targetLanguage) { _, _ in Task { await runRewrite(forceRefresh: false) } }
    }

    // MARK: - Header & Controls

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space2 + 2) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.24), lineWidth: 1)
                Image(systemName: "wand.and.sparkles").font(.system(size: 13.5, weight: .semibold)).foregroundStyle(palette.accentAi)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(l("clarity_ai.sheet.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary).lineLimit(1)
                Text(l("clarity_ai.sheet.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)
            glossaryPill
            sourceModeBadges

            Button(l("clarity_ai.sheet.done")) { dismiss() }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .focusEffectDisabled()
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasList)
    }

    private var glossaryPill: some View {
        let label = glossaryCount > 0 ? lf("clarity_ai.badge.glossary_locked", Int64(glossaryCount)) : l("clarity_ai.badge.glossary_none")
        return HStack(spacing: 4) {
            Image(systemName: glossaryCount > 0 ? "lock.doc" : "doc.text").font(.system(size: 10, weight: .semibold))
            Text(label)
        }
        .plumeFont(PlumeTypography.timestamp).fontWeight(.semibold)
        .foregroundStyle(glossaryCount > 0 ? palette.accentPrimary : palette.inkSecondary)
        .padding(.horizontal, 8).padding(.vertical, 3)
        .background(Capsule().fill(glossaryCount > 0 ? palette.accentPrimarySoft : palette.surfaceSubtle))
    }

    @ViewBuilder
    private var sourceModeBadges: some View {
        HStack(spacing: 4) {
            if isFromCache {
                pillBadge(l("clarity_ai.badge.cached"), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
            }
            if isAiEnabled && !isCloudBlockedByPrivacy {
                let text = isLocalEndpoint ? lf("clarity_ai.badge.live_local", endpointHost) : lf("clarity_ai.badge.live_cloud", endpointHost)
                pillBadge(text, fg: isLocalEndpoint ? palette.accentSuccess : palette.accentPrimary,
                          bg: isLocalEndpoint ? palette.accentSuccessSoft : palette.accentPrimarySoft)
            } else {
                pillBadge(l("clarity_ai.badge.demo"), fg: palette.accentAi, bg: palette.accentAiSoft)
            }
        }
    }

    private var controlsBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            HStack(spacing: 6) {
                ForEach(ComposeClarityAiPreset.allCases) { presetChip($0) }
            }
            Spacer(minLength: PlumeMetrics.space2)

            Picker("", selection: $targetLanguage) {
                ForEach(TranslationTargetLanguage.allCases) { lang in Text(lang.nativeName).tag(lang) }
            }
            .labelsHidden().frame(width: 120).help(l("clarity_ai.sheet.target_lang"))

            Button {
                Task { await runRewrite(forceRefresh: true) }
            } label: {
                HStack(spacing: 4) {
                    if isLoading { ProgressView().controlSize(.mini) }
                    else { Image(systemName: "arrow.clockwise").font(.system(size: 10.5, weight: .semibold)) }
                    Text(isLoading ? l("clarity_ai.sheet.rewriting") : l("clarity_ai.sheet.regenerate"))
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .disabled(isLoading || (!hasDraftContent && !isDemoMode))
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.canvasDetail)
    }

    private func presetChip(_ preset: ComposeClarityAiPreset) -> some View {
        let isSelected = selectedPreset == preset
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
        return Button {
            guard selectedPreset != preset else { return }
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { selectedPreset = preset }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: preset.systemImage).font(.system(size: 10.5, weight: .semibold))
                Text(preset.localizedTitle(localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption).fontWeight(isSelected ? .semibold : .medium).lineLimit(1)
            }
            .foregroundStyle(isSelected ? palette.accentAi : palette.inkSecondary)
            .padding(.horizontal, 9).padding(.vertical, 5)
            .background(shape.fill(isSelected ? palette.accentAiSoft : palette.surfaceSubtle))
            .overlay(shape.strokeBorder(isSelected ? palette.accentAi.opacity(0.36) : palette.borderSubtle, lineWidth: 1))
            .contentShape(shape)
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
        .focusEffectDisabled()
        .help(preset.localizedSubtitle(localeCode: localeCode))
    }

    // MARK: - Telemetry & Fact Guard Strip

    private var telemetryAndFactGuardStrip: some View {
        let delta = liveDelta
        let guardInfo = liveFactGuard
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        let origGrade = ComposeClarityL10n.gradeLabel(for: delta.originalReport.grade, localeCode: localeCode)
        let newGrade = ComposeClarityL10n.gradeLabel(for: delta.rewrittenReport.grade, localeCode: localeCode)
        let volumeText = delta.combinedUnitDeltaPercent == 0
            ? l("clarity_ai.telemetry.volume_even")
            : lf("clarity_ai.telemetry.volume_delta", Int64(delta.combinedUnitDeltaPercent))
        let origRead = ComposeClarityL10n.formattedDuration(seconds: delta.originalReport.estimatedReadSeconds, localeCode: localeCode)
        let newRead = ComposeClarityL10n.formattedDuration(seconds: delta.rewrittenReport.estimatedReadSeconds, localeCode: localeCode)
        let readSaved = ComposeClarityL10n.formattedDuration(seconds: delta.secondsSaved, localeCode: localeCode)

        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: PlumeMetrics.space2) {
                Image(systemName: "gauge.with.dots.needle.33percent").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(palette.accentPrimary)
                Text(l("clarity_ai.telemetry.title")).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                pillBadge(lf("clarity_ai.telemetry.grade_transition", origGrade, newGrade),
                          fg: gradeColor(delta.rewrittenReport.grade), bg: gradeSoftBg(delta.rewrittenReport.grade))
                pillBadge(volumeText, fg: delta.combinedUnitDeltaPercent <= 0 ? palette.accentSuccess : palette.inkSecondary,
                          bg: delta.combinedUnitDeltaPercent <= 0 ? palette.accentSuccessSoft : palette.surfaceSubtle)
                if delta.secondsSaved > 0 {
                    pillBadge(lf("clarity_ai.telemetry.read_saved", readSaved), fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
                }
                Spacer(minLength: 4)
                factGuardBadge(guardInfo)
            }

            HStack(spacing: PlumeMetrics.space3) {
                Label(lf("clarity_ai.telemetry.read_time_fmt", origRead, newRead), systemImage: "clock")
                    .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                Label(lf("clarity_ai.telemetry.words_cjk_fmt", Int64(delta.rewrittenReport.wordCount), Int64(delta.rewrittenReport.cjkCharCount)),
                      systemImage: "textformat.123")
                    .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                Spacer(minLength: 0)
                Text(selectedPreset.localizedSubtitle(localeCode: localeCode))
                    .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
            }

            if !guardInfo.isClean {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.accentWarning)
                    Text(lf("clarity_ai.fact_guard.missing_prefix", guardInfo.missingTokens.joined(separator: ", ")))
                        .plumeFont(PlumeTypography.caption).foregroundStyle(palette.accentWarning).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(PlumeMetrics.space3).background(shape.fill(palette.surfaceCard)).overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func factGuardBadge(_ info: ComposeClarityAiFactGuard) -> some View {
        let label: String = if info.totalCount == 0 { l("clarity_ai.fact_guard.none") }
        else if info.isClean { lf("clarity_ai.fact_guard.clean", Int64(info.preservedCount), Int64(info.totalCount)) }
        else { lf("clarity_ai.fact_guard.warning", Int64(info.missingTokens.count)) }
        return HStack(spacing: 4) {
            Image(systemName: info.isClean ? "checkmark.shield.fill" : "exclamationmark.shield.fill").font(.system(size: 10, weight: .semibold))
            Text(label)
        }
        .plumeFont(PlumeTypography.timestamp).fontWeight(.semibold)
        .foregroundStyle(info.isClean ? palette.accentSuccess : palette.accentWarning)
        .padding(.horizontal, 8).padding(.vertical, 3)
        .background(Capsule().fill(info.isClean ? palette.accentSuccessSoft : palette.accentWarningSoft))
    }

    // MARK: - Editable Subject & Body

    private var editorCardsSection: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text(l("clarity_ai.editor.subject_label")).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkSecondary)
                    Spacer()
                    Text(lf("clarity_ai.editor.char_count", Int64(editedSubject.count)))
                        .plumeFont(PlumeTypography.timestamp).foregroundStyle(editedSubject.count > 48 ? palette.accentWarning : palette.inkTertiary)
                }
                TextField(l("clarity_ai.editor.subject_placeholder"), text: $editedSubject)
                    .textFieldStyle(.plain).plumeFont(PlumeTypography.rowSubjectUnread).foregroundStyle(palette.inkPrimary)
                    .padding(.horizontal, 10).padding(.vertical, 7)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }

            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text(l("clarity_ai.editor.body_label")).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkSecondary)
                    Spacer()
                    Text(lf("clarity_ai.editor.char_count", Int64(editedBody.count))).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                }
                TextEditor(text: $editedBody)
                    .font(PlumeTypography.body.font).foregroundStyle(palette.inkPrimary).scrollContentBackground(.hidden)
                    .padding(6).frame(minHeight: 145, maxHeight: 195)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
        }
        .padding(PlumeMetrics.space3).background(shape.fill(palette.surfaceCard)).overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Clarity Improvements & Cultural Tip

    @ViewBuilder
    private var insightsSection: some View {
        if let res = result, (!res.clarityChanges.isEmpty || !res.jargonNotes.isEmpty || !(res.culturalTip ?? "").isEmpty) {
            let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
            VStack(alignment: .leading, spacing: 8) {
                if !res.clarityChanges.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(l("clarity_ai.insights.changes_title")).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                        ForEach(res.clarityChanges, id: \.self) { change in
                            HStack(alignment: .top, spacing: 6) {
                                Image(systemName: "checkmark.circle.fill").font(.system(size: 10.5)).foregroundStyle(palette.accentSuccess).padding(.top, 2)
                                Text(change).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
                if !res.jargonNotes.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(l("clarity_ai.insights.jargon_title")).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                        ForEach(res.jargonNotes, id: \.self) { note in
                            Text(note).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkPrimary)
                                .padding(.horizontal, 8).padding(.vertical, 3)
                                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                        }
                    }
                }
                if let tip = res.culturalTip, !tip.isEmpty {
                    HStack(alignment: .top, spacing: 7) {
                        Image(systemName: "globe.asia.australia.fill").font(.system(size: 11.5)).foregroundStyle(palette.accentAi).padding(.top, 1)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(l("clarity_ai.insights.cultural_tip_title")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.accentAi)
                            Text(tip).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(8).frame(maxWidth: .infinity, alignment: .leading)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft))
                }
            }
            .padding(PlumeMetrics.space3).background(shape.fill(palette.surfaceCard)).overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
    }

    // MARK: - Bilingual Parallel Mirror & Back-Translation

    private var bilingualAndBackTranslationCard: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        let hasParallel = !editedParallel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { showParallelCard.toggle() }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: showParallelCard ? "chevron.down" : "chevron.right").font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.inkTertiary)
                        Image(systemName: "rectangle.split.2x1").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(palette.accentPrimary)
                        Text(l("clarity_ai.bilingual.title")).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                    }
                }
                .buttonStyle(.plain)

                Spacer(minLength: 0)

                Button {
                    Task { await refreshBackTranslation() }
                } label: {
                    HStack(spacing: 4) {
                        if isBackTranslating { ProgressView().controlSize(.mini) }
                        else { Image(systemName: "arrow.triangle.2.circlepath").font(.system(size: 10, weight: .semibold)) }
                        Text(l("clarity_ai.back.refresh"))
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .disabled(isBackTranslating || editedBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }

            if showParallelCard {
                if hasParallel {
                    TextEditor(text: $editedParallel)
                        .font(PlumeTypography.callout.font).foregroundStyle(palette.inkPrimary).scrollContentBackground(.hidden)
                        .padding(6).frame(minHeight: 82, maxHeight: 130)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                } else {
                    Text(l("clarity_ai.bilingual.empty_hint")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkTertiary)
                }

                Divider().overlay(palette.borderSubtle)

                VStack(alignment: .leading, spacing: 4) {
                    Text(l("clarity_ai.back.title")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkSecondary)
                    if isBackTranslating {
                        HStack(spacing: 6) {
                            ProgressView().controlSize(.mini)
                            Text(l("clarity_ai.back.loading")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                        }
                    } else if let backText = backTranslationText, !backText.isEmpty {
                        Text(backText).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary)
                            .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                    } else {
                        Text(l("clarity_ai.back.empty_hint")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkTertiary)
                    }
                }
            }
        }
        .padding(PlumeMetrics.space3).background(shape.fill(palette.surfaceCard)).overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Banners & Footer

    @ViewBuilder
    private var statusBanners: some View {
        if isCloudBlockedByPrivacy {
            alertBanner(icon: "lock.shield", tint: palette.accentWarning, bg: palette.accentWarningSoft,
                        title: l("clarity_ai.privacy.blocked_title"), subtitle: l("clarity_ai.privacy.blocked_subtitle"))
        } else if !isAiEnabled && !isDemoMode {
            alertBanner(icon: "sparkles.rectangle.stack", tint: palette.accentWarning, bg: palette.accentWarningSoft,
                        title: l("clarity_ai.disabled.title"), subtitle: l("clarity_ai.disabled.subtitle"))
        }
        if let errorMessage, !errorMessage.isEmpty {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 11.5)).foregroundStyle(palette.accentDanger)
                Text(errorMessage).plumeFont(PlumeTypography.caption).foregroundStyle(palette.accentDanger).lineLimit(2)
                Spacer()
            }
            .padding(.horizontal, 10).padding(.vertical, 7)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentDangerSoft))
        }
    }

    private func alertBanner(icon: String, tint: Color, bg: Color, title: String, subtitle: String) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return HStack(spacing: PlumeMetrics.space3) {
            Image(systemName: icon).font(.system(size: 16, weight: .semibold)).foregroundStyle(tint)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).plumeFont(PlumeTypography.callout).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                Text(subtitle).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: PlumeMetrics.space2)
            Button(l("clarity_ai.disabled.open_settings")) { dismiss(); onOpenAiSettings() }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
        }
        .padding(PlumeMetrics.space3).background(shape.fill(bg.opacity(0.65))).overlay(shape.strokeBorder(tint.opacity(0.32), lineWidth: 1))
    }

    private var emptyDraftCard: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return VStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "doc.text.magnifyingglass").font(.system(size: 24, weight: .medium)).foregroundStyle(palette.inkTertiary)
            Text(l("clarity_ai.empty.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
            Text(l("clarity_ai.empty.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).multilineTextAlignment(.center)
            if let onLoadDemoSample {
                Button(l("clarity_ai.empty.load_demo")) {
                    let sample = onLoadDemoSample()
                    activeSourceSubject = sample.subject
                    activeSourceBody = sample.body
                    Task { await runRewrite(forceRefresh: true) }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true)).padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity).padding(PlumeMetrics.space6)
        .background(shape.fill(palette.surfaceCard)).overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private var loadingCard: some View {
        HStack(spacing: 8) {
            ProgressView().controlSize(.small)
            Text(l("clarity_ai.loading")).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary)
        }
        .frame(maxWidth: .infinity).padding(PlumeMetrics.space5)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
    }

    private var footerContent: some View {
        let canApply = result != nil && (
            !editedSubject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                || !editedBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        )
        let hasParallel = !editedParallel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

        return HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "signature").font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.accentAi)
            Text(l("clarity_ai.footer.signature_note")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkTertiary).lineLimit(1)
            Spacer(minLength: PlumeMetrics.space2)

            if canUndo {
                Button { onUndo(); dismiss() } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.uturn.backward").font(.system(size: 10.5, weight: .semibold))
                        Text(l("clarity_ai.action.undo"))
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: false))
            }
            if copiedFeedback {
                Label(l("clarity_ai.action.copied"), systemImage: "checkmark.circle.fill")
                    .plumeFont(PlumeTypography.caption).foregroundStyle(palette.accentSuccess)
            }
            Button(l("clarity_ai.action.copy")) { copyRewrittenToPasteboard() }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: false)).disabled(!canApply)

            if hasParallel {
                Button(l("clarity_ai.action.insert_bilingual")) {
                    onInsertBilingual(editedSubject, editedBody, editedParallel, targetLanguage); dismiss()
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: false)).disabled(!canApply)
            }
            Button {
                guard canApply else { return }
                onApplyDraft(editedSubject, editedBody); dismiss()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "checkmark.circle.fill").font(.system(size: 11.5, weight: .semibold))
                    Text(l("clarity_ai.action.apply"))
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: false)).disabled(!canApply)
        }
    }

    // MARK: - Helpers & Async Actions

    @MainActor
    private func runRewrite(forceRefresh: Bool) async {
        guard hasDraftContent || isDemoMode else { result = nil; isFromCache = false; return }
        errorMessage = nil; isLoading = true; defer { isLoading = false }
        do {
            let outcome = try await onRunRewrite(selectedPreset, targetLanguage, forceRefresh)
            result = outcome.result
            isFromCache = outcome.isCached
            editedSubject = outcome.result.rewrittenSubject
            editedBody = outcome.result.rewrittenBody
            editedParallel = outcome.result.parallelTranslation ?? ""
            backTranslationText = outcome.result.backTranslation
            if needsCrossLangBackTranslation && (backTranslationText ?? "").isEmpty && isAiEnabled && !isCloudBlockedByPrivacy {
                await refreshBackTranslation()
            }
        } catch {
            errorMessage = lf("clarity_ai.error.prefix", error.localizedDescription)
        }
    }

    @MainActor
    private func refreshBackTranslation() async {
        guard !isBackTranslating else { return }
        let bodySource = editedParallel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? editedBody : editedParallel
        guard !bodySource.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        isBackTranslating = true; defer { isBackTranslating = false }
        do {
            backTranslationText = try await onRunBackTranslation(editedSubject, bodySource, targetLanguage)
        } catch {
            errorMessage = lf("clarity_ai.error.prefix", error.localizedDescription)
        }
    }

    private func copyRewrittenToPasteboard() {
        let subj = editedSubject.trimmingCharacters(in: .whitespacesAndNewlines)
        let body = editedBody.trimmingCharacters(in: .whitespacesAndNewlines)
        let parallel = editedParallel.trimmingCharacters(in: .whitespacesAndNewlines)
        var sections = [subj, body].filter { !$0.isEmpty }
        if !parallel.isEmpty { sections.append("---\n\(parallel)") }
        let payload = sections.joined(separator: "\n\n")
        guard !payload.isEmpty else { return }
        let pb = NSPasteboard.general; pb.clearContents(); pb.setString(payload, forType: .string)
        copiedFeedback = true
        Task {
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { copiedFeedback = false }
        }
    }

    private func pillBadge(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(fg)
            .padding(.horizontal, 7.5).padding(.vertical, 2.5).background(Capsule(style: .continuous).fill(bg)).lineLimit(1)
    }

    private func gradeColor(_ grade: ComposeClarityGrade) -> Color {
        switch grade {
        case .empty: palette.inkSecondary; case .crisp: palette.accentSuccess
        case .attention: palette.accentWarning; case .blocker: palette.accentDanger
        }
    }

    private func gradeSoftBg(_ grade: ComposeClarityGrade) -> Color {
        switch grade {
        case .empty: palette.surfaceSubtle; case .crisp: palette.accentSuccessSoft
        case .attention: palette.accentWarningSoft; case .blocker: palette.accentDangerSoft
        }
    }
}
