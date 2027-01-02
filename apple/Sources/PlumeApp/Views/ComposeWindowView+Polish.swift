import AppKit
import PlumeModels
import PlumeAppCore
import PlumeComposeKit
import PlumeComposeUI
import SwiftUI

extension ComposeWindowView {
    // MARK: - AI Polish Menu & Preview Panel

    func polishMenu(compact: Bool = false) -> some View {
        let isPolishActive = store.isPolishingDraft || store.polishPreviewVisible
        let isSubtleIdle = !isPolishActive && !hasTranslatableContent
        let pillShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)

        return Menu {
            if !isAiConfigured {
                Button {
                    store.selectedSettingsTab = .ai
                    openSettings()
                } label: {
                    Label(store.l("compose.polish.menu.open_ai_settings"), systemImage: "gearshape")
                }
            } else {
                Section(store.l("compose.polish.menu.styles_section")) {
                    ForEach(ComposePolishStyle.allCases) { style in
                        Button {
                            selectedPolishStyle = style
                            triggerPolish(style: style)
                        } label: {
                            Label(
                                style.localizedTitle(localeCode: store.effectiveLocaleCode),
                                systemImage: style.sfSymbol
                            )
                        }
                        .disabled(isPolishCloudBlockedByPrivacy)
                    }
                }

                Divider()

                Toggle(store.l("compose.polish.menu.include_subject"), isOn: $polishIncludeSubject)

                if isPolishCloudBlockedByPrivacy {
                    Divider()
                    Text(store.l("compose.translate.menu.ai_blocked_local_only"))
                }
            }

            Divider()

            Button {
                openPolishAiStudio()
            } label: {
                Label(
                    ComposePolishAiL10n.string(
                        "compose.polish_studio.menu.open",
                        localeCode: store.effectiveLocaleCode
                    ),
                    systemImage: "slider.horizontal.3"
                )
            }

            Button {
                openHonorificsAiStudio()
            } label: {
                Label(
                    ComposeHonorificsL10n.string(
                        "compose.honorifics_studio.menu.open",
                        localeCode: store.effectiveLocaleCode
                    ),
                    systemImage: "character.book.closed"
                )
            }

            Button {
                openRegionalLocalizerStudio()
            } label: {
                Label(
                    ComposeRegionalLocalizerL10n.string(
                        "compose.regional_localizer.menu.open",
                        localeCode: store.effectiveLocaleCode
                    ),
                    systemImage: "globe.badge.chevron.backward"
                )
            }

            composeRagGroundingMenuButton()
            composeSelectionRewriteMenuButton()
        } label: {
            HStack(spacing: compact ? 3.5 : 5) {
                if store.isPolishingDraft && !reduceMotion {
                    ProgressView()
                        .controlSize(.mini)
                        .scaleEffect(0.7)
                        .frame(width: 12, height: 12)
                } else {
                    Image(systemName: "sparkles")
                        .font(.system(size: 11.5, weight: .medium))
                }
                if !compact {
                    Text(store.l("compose.polish.button"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                        .lineLimit(1)
                }
                Image(systemName: "chevron.down")
                    .font(.system(size: compact ? 8 : 8.5, weight: .semibold))
                    .foregroundStyle(isPolishActive ? palette.accentAi.opacity(0.85) : palette.inkTertiary)
            }
            .foregroundStyle(
                isPolishActive
                    ? palette.accentAi
                    : (isSubtleIdle ? palette.inkSecondary : palette.inkPrimary)
            )
            .padding(.horizontal, compact ? 7 : 8.5)
            .padding(.vertical, 6)
            .background(
                pillShape.fill(isPolishActive ? palette.accentAiSoft : palette.surfaceSubtle)
            )
            .overlay(
                pillShape.strokeBorder(
                    isPolishActive
                        ? palette.accentAi.opacity(0.34)
                        : palette.borderStrong.opacity(0.72),
                    lineWidth: 1
                )
            )
            .contentShape(pillShape)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .focusEffectDisabled()
        .fixedSize()
        .help(store.l("compose.polish.button_help"))
        .accessibilityLabel(store.l("compose.polish.button"))
        .composePolishAiStudioSheetHost(
            store: store,
            isCloudBlockedByPrivacy: isPolishCloudBlockedByPrivacy,
            isLocalEndpoint: isLocalEndpoint,
            endpointHost: endpointHost,
            onOpenAiSettings: {
                store.selectedSettingsTab = .ai
                openSettings()
            },
            onApplyVariant: { variant, scope in
                applyPolishStudioVariant(variant, scope: scope)
            }
        )
        .composeHonorificsAiStudioSheetHost(
            store: store,
            isCloudBlockedByPrivacy: isPolishCloudBlockedByPrivacy,
            isLocalEndpoint: isLocalEndpoint,
            endpointHost: endpointHost,
            onOpenAiSettings: {
                store.selectedSettingsTab = .ai
                openSettings()
            },
            onApplyPackage: { pkg, culture in
                applyHonorificPackage(pkg, culture: culture)
            },
            onApplyFullDraft: { report in
                applyHonorificFullDraft(report)
            }
        )
        .composeRegionalLocalizerSheetHost(
            store: store,
            isCloudBlockedByPrivacy: isPolishCloudBlockedByPrivacy,
            isLocalEndpoint: isLocalEndpoint,
            endpointHost: endpointHost,
            onOpenAiSettings: {
                store.selectedSettingsTab = .ai
                openSettings()
            },
            onApplyLocalization: { report, includeSubject in
                applyRegionalLocalization(report, includeSubject: includeSubject)
            }
        )
        .composeRagGroundingSheetHost(
            store: store,
            onInsertAtEnd: { text in
                insertRagGroundingTextAtEnd(text)
            },
            onReplaceDraftBody: { text in
                replaceDraftBodyWithRagGroundingText(text)
            },
            onUndoLastInsert: {
                undoLastRagGroundingInsertion()
            },
            onLoadDemoDraft: (store.isDemoMode || CommandLine.arguments.contains("--demo")) ? {
                loadRagGroundingDemoConflictDraft()
            } : nil
        )
        .composeSelectionRewriteSheetHost(
            store: store,
            onRecaptureSelection: {
                captureLiveComposeEditorSelection()
            },
            onApplyReplacement: { span, rewrittenText in
                applySelectionRewriteReplacement(span: span, rewrittenText: rewrittenText)
            },
            onUndoLastReplace: {
                undoLastSelectionRewriteReplacement()
            },
            onLoadDemoScenario: (store.isDemoMode || CommandLine.arguments.contains("--demo")) ? { scenario in
                loadSelectionRewriteDemoScenario(scenario)
            } : nil
        )
    }

    var polishPreviewPanel: some View {
        let isLocalOrDemo = store.polishStreamIsLocalAI || (!store.settings.ai.enabled && store.isDemoMode)
        let host = store.polishStreamEndpointHost.isEmpty ? "Demo" : store.polishStreamEndpointHost
        let accentColor = isLocalOrDemo ? palette.accentAi : palette.accentWarning
        let hasPreviewText = !store.polishPreviewBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !(store.polishPreviewSubject?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)

        return PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(
                top: PlumeMetrics.space3,
                leading: PlumeMetrics.space3,
                bottom: PlumeMetrics.space3,
                trailing: PlumeMetrics.space3
            ),
            elevation: .card,
            accentBarColor: accentColor
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                HStack(spacing: PlumeMetrics.space2) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(palette.accentAi)
                    Text(store.lf(
                        "compose.polish.preview.title",
                        store.polishStreamStyle.localizedTitle(localeCode: store.effectiveLocaleCode)
                    ))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)

                    if isLocalOrDemo {
                        Label(store.lf("compose.translate.badge.local_ai", host), systemImage: "desktopcomputer")
                            .plumeFont(PlumeTypography.sectionHeader)
                            .foregroundStyle(palette.accentSuccess)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(palette.accentSuccessSoft)
                            .clipShape(Capsule())
                    } else {
                        Label(store.lf("compose.translate.badge.cloud_ai", host), systemImage: "cloud")
                            .plumeFont(PlumeTypography.sectionHeader)
                            .foregroundStyle(palette.accentWarning)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(palette.accentWarningSoft)
                            .clipShape(Capsule())
                    }

                    Spacer()

                    if store.isPolishingDraft {
                        Button {
                            store.cancelComposePolishStream()
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "stop.fill")
                                    .font(.system(size: 8.5, weight: .semibold))
                                Text(store.l("compose.polish.preview.stop"))
                                    .plumeFont(PlumeTypography.timestamp)
                                    .fontWeight(.medium)
                            }
                            .foregroundStyle(palette.accentAi)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(
                                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                    .fill(palette.accentAiSoft)
                            )
                            .overlay(
                                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                    .strokeBorder(palette.accentAi.opacity(0.30), lineWidth: 1)
                            )
                        }
                        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                    }

                    PlumeIconButton(
                        systemImage: "xmark",
                        size: 22,
                        iconSize: 10,
                        helpText: store.l("compose.translate.preview.close")
                    ) {
                        dismissPolishPreview()
                    }
                }

                if let err = store.polishStreamError {
                    HStack(spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(palette.accentWarning)
                        Text(err)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                            .lineLimit(3)
                    }
                    .padding(.vertical, PlumeMetrics.space1)
                } else {
                    if store.isPolishingDraft && !hasPreviewText {
                        HStack(spacing: PlumeMetrics.space2) {
                            ProgressView()
                                .controlSize(.small)
                            Text(store.l("compose.polish.preview.streaming"))
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(palette.inkSecondary)
                        }
                        .padding(.vertical, PlumeMetrics.space1)
                    }

                    if let polishedSubj = store.polishPreviewSubject,
                       !polishedSubj.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Text(store.lf("compose.translate.preview.subject_prefix", polishedSubj))
                            .plumeFont(PlumeTypography.rowSubjectUnread)
                            .foregroundStyle(palette.inkPrimary)
                            .textSelection(.enabled)
                            .lineLimit(2)
                    }

                    if !store.polishPreviewBody.isEmpty {
                        let split = ComposeSignatureHelper.splitBodyAndSignature(
                            store.composeState.body,
                            signature: store.activeComposeSignature
                        )
                        let inlineModeBinding = Binding<ComposePolishInlineDisplayMode>(
                            get: { ComposePolishAiStudioCoordinator.shared.inlinePreviewDiffMode },
                            set: { ComposePolishAiStudioCoordinator.shared.inlinePreviewDiffMode = $0 }
                        )
                        ComposePolishAiDiffStripView(
                            originalText: split.editableBody,
                            polishedText: store.polishPreviewBody,
                            originalSubject: store.composeState.subject,
                            polishedSubject: store.polishPreviewSubject,
                            isStreaming: store.isPolishingDraft,
                            maxBodyHeight: 136,
                            mode: inlineModeBinding,
                            localeCode: store.effectiveLocaleCode
                        )
                    }

                    if !store.isPolishingDraft && hasPreviewText {
                        HStack(spacing: PlumeMetrics.space2) {
                            Button {
                                applyPolishReplacement()
                            } label: {
                                Text(store.l("compose.polish.preview.replace"))
                                    .plumeFont(PlumeTypography.caption)
                                    .fontWeight(.semibold)
                                    .foregroundStyle(palette.inkOnAccent)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(
                                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                            .fill(palette.accentPrimary)
                                    )
                            }
                            .buttonStyle(PlumePressButtonStyle())

                            Button {
                                copyPolishPreviewToPasteboard()
                            } label: {
                                HStack(spacing: 4) {
                                    if copiedPolishPreview {
                                        Image(systemName: "checkmark")
                                            .font(.system(size: 10, weight: .bold))
                                    }
                                    Text(
                                        copiedPolishPreview
                                            ? store.l("compose.translate.preview.copied")
                                            : store.l("compose.translate.preview.copy")
                                    )
                                }
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(.medium)
                                .foregroundStyle(copiedPolishPreview ? palette.accentSuccess : palette.inkSecondary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(
                                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                        .fill(copiedPolishPreview ? palette.accentSuccessSoft : palette.surfaceSubtle)
                                )
                                .overlay(
                                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                        .strokeBorder(
                                            copiedPolishPreview ? palette.accentSuccess.opacity(0.32) : palette.borderSubtle,
                                            lineWidth: 1
                                        )
                                )
                            }
                            .buttonStyle(PlumePressButtonStyle())

                            Button {
                                triggerPolish(style: store.polishStreamStyle)
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "arrow.clockwise")
                                        .font(.system(size: 10, weight: .semibold))
                                    Text(store.l("compose.polish.preview.retry"))
                                }
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(.medium)
                                .foregroundStyle(palette.inkSecondary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(
                                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                        .fill(palette.surfaceSubtle)
                                )
                                .overlay(
                                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                        .strokeBorder(palette.borderSubtle, lineWidth: 1)
                                )
                            }
                            .buttonStyle(PlumePressButtonStyle())

                            Button {
                                openPolishAiStudio()
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "rectangle.split.3x1")
                                        .font(.system(size: 10, weight: .semibold))
                                    Text(
                                        ComposePolishAiL10n.string(
                                            "compose.polish_studio.preview.compare_3",
                                            localeCode: store.effectiveLocaleCode
                                        )
                                    )
                                }
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(.medium)
                                .foregroundStyle(palette.accentAi)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(
                                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                        .fill(palette.accentAiSoft)
                                )
                                .overlay(
                                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                        .strokeBorder(palette.accentAi.opacity(0.30), lineWidth: 1)
                                )
                            }
                            .buttonStyle(PlumePressButtonStyle())

                            Spacer()
                        }
                        .padding(.top, 2)
                    }
                }
            }
        }
    }

    // MARK: - Post-Apply Undo Strip & Send Error Banner

    func undoStrip(_ undo: ComposeUndoSnapshot) -> some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 10),
            elevation: .flat,
            accentBarColor: palette.accentPrimary,
            tint: palette.accentPrimary
        ) {
            HStack(spacing: PlumeMetrics.space2) {
                Image(systemName: "arrow.uturn.backward.circle.fill")
                    .font(.system(size: 13))
                    .foregroundStyle(palette.accentPrimary)
                Text(undoDescription(for: undo))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkPrimary)
                Spacer()
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        store.composeState.subject = undo.subject
                        store.composeState.body = undo.body
                        undoSnapshot = nil
                    }
                } label: {
                    Text(store.l("compose.translate.undo.restore"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.accentPrimary)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                .fill(palette.accentPrimarySoft)
                        )
                }
                .buttonStyle(PlumePressButtonStyle())

                PlumeIconButton(
                    systemImage: "xmark",
                    size: 22,
                    iconSize: 10,
                    helpText: store.l("compose.translate.preview.close")
                ) {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        undoSnapshot = nil
                    }
                }
            }
        }
    }

    func draftStreamErrorBanner(_ err: String) -> some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 10),
            elevation: .flat,
            accentBarColor: palette.accentDanger,
            tint: palette.accentDanger
        ) {
            HStack(spacing: PlumeMetrics.space2) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(palette.accentDanger)
                Text(err)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: PlumeMetrics.space2)
                if store.canRetryDraftStream {
                    PlumeSubtlePillButton(title: store.l("translation.retry")) {
                        Task { await store.retryLastDraftReplyStream() }
                    }
                }
                PlumeIconButton(
                    systemImage: "xmark",
                    size: 22,
                    iconSize: 10,
                    helpText: store.l("compose.translate.preview.close"),
                    accessibilityLabelText: store.l("compose.translate.preview.close")
                ) {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        store.draftStreamError = nil
                    }
                }
            }
        }
    }

    func sendErrorBanner(_ err: String) -> some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 10),
            elevation: .flat,
            accentBarColor: palette.accentDanger,
            tint: palette.accentDanger
        ) {
            HStack(spacing: PlumeMetrics.space2) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(palette.accentDanger)
                Text(err)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: PlumeMetrics.space2)
                PlumeIconButton(
                    systemImage: "xmark",
                    size: 22,
                    iconSize: 10,
                    helpText: store.l("compose.translate.preview.close")
                ) {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        sendError = nil
                        store.lastComposeError = nil
                    }
                }
            }
        }
    }

    // MARK: - AI Polish Actions

    private func undoDescription(for undo: ComposeUndoSnapshot) -> String {
        switch undo.mode {
        case .replace(let lang):
            return store.lf("compose.translate.undo.applied_replace", lang.nativeName)
        case .bilingual(let lang):
            return store.lf("compose.translate.undo.applied_bilingual", lang.nativeName)
        case .polish(let style):
            return store.lf(
                "compose.polish.undo.applied",
                style.localizedTitle(localeCode: store.effectiveLocaleCode)
            )
        }
    }

    private func triggerPolish(style: ComposePolishStyle) {
        // Keep drawer area mutually exclusive with Translation preview
        dismissTranslationPreview()

        let split = ComposeSignatureHelper.splitBodyAndSignature(
            store.composeState.body,
            signature: store.activeComposeSignature
        )
        let hasBody = !split.editableBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let hasSubject = polishIncludeSubject && !store.composeState.subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        guard hasBody || hasSubject else {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                store.clearComposePolishState()
                store.polishStreamStyle = style
                store.polishPreviewVisible = true
                store.polishStreamError = store.l("compose.polish.error.empty")
            }
            return
        }

        if isPolishCloudBlockedByPrivacy {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                store.clearComposePolishState()
                store.polishStreamStyle = style
                store.polishPreviewVisible = true
                store.polishStreamError = store.l("compose.polish.error.local_only_blocked")
            }
            return
        }

        if !isAiConfigured {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                store.clearComposePolishState()
                store.polishStreamStyle = style
                store.polishPreviewVisible = true
                store.polishStreamError = store.l("compose.polish.error.ai_not_enabled")
            }
            return
        }

        if isRealCloudAi && !store.composeCloudTranslateConfirmed {
            pendingCloudPolishStyle = style
            showCloudPolishConfirmAlert = true
            return
        }

        runAiPolish(style: style)
    }

    func runAiPolish(style: ComposePolishStyle) {
        copiedPolishPreview = false
        Task {
            await store.startComposePolish(style: style, includeSubject: polishIncludeSubject)
        }
    }

    private func dismissPolishPreview() {
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            store.clearComposePolishState()
            copiedPolishPreview = false
        }
    }

    private func applyPolishReplacement() {
        let snapshot = ComposeUndoSnapshot(
            subject: store.composeState.subject,
            body: store.composeState.body,
            mode: .polish(store.polishStreamStyle)
        )
        store.applyComposePolishPreview()
        draftSaved = false
        scheduleDraftAutosave()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            undoSnapshot = snapshot
            copiedPolishPreview = false
        }
    }

    private func copyPolishPreviewToPasteboard() {
        var pieces: [String] = []
        if let subj = store.polishPreviewSubject,
           !subj.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            pieces.append(subj)
        }
        if !store.polishPreviewBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            pieces.append(store.polishPreviewBody)
        }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(pieces.joined(separator: "\n\n"), forType: .string)
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            copiedPolishPreview = true
        }
    }
}
