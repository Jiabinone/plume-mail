import PlumeAppCore
import PlumeComposeKit
import PlumeModels
import SwiftUI

/// Cross-Language Verify Studio drawer: cultural register calibration chips,
/// translated preview, local factual preservation check, and AI back-translation verification.
package struct ComposeCrossLangVerifyCardView: View {
    package let targetLanguage: TranslationTargetLanguage
    package let selectedEngine: TranslationEngine
    package let isLocalEndpoint: Bool
    package let endpointHost: String
    package let selectedRegister: ComposeCulturalRegister
    package let isTranslating: Bool
    package let translationError: String?
    package let preview: ComposeCrossLangPreviewData?
    package let backTranslation: ComposeBackTranslationVerification?
    package let isBackTranslating: Bool
    package let backTranslationError: String?
    package let copiedPreview: Bool
    package let canUseAiRegisterCalibration: Bool
    package let backTargetLanguage: TranslationTargetLanguage
    package let localeCode: String
    package let streamSnapshot: ComposeStreamingSessionSnapshot
    package let onSelectRegister: (ComposeCulturalRegister) -> Void
    package let onVerifyMeaning: () -> Void
    package let onClearBackTranslation: () -> Void
    package let onStopStream: () -> Void
    package let onReenforceGlossary: () -> Void
    package let onSaveGlossaryTerm: (String, String) -> Void
    package let onReplace: (ComposeCrossLangPreviewData) -> Void
    package let onInsertBilingual: (ComposeCrossLangPreviewData) -> Void
    package let onCopy: (ComposeCrossLangPreviewData) -> Void
    package let onClose: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    package init(
        targetLanguage: TranslationTargetLanguage,
        selectedEngine: TranslationEngine,
        isLocalEndpoint: Bool,
        endpointHost: String,
        selectedRegister: ComposeCulturalRegister,
        isTranslating: Bool,
        translationError: String?,
        preview: ComposeCrossLangPreviewData?,
        backTranslation: ComposeBackTranslationVerification?,
        isBackTranslating: Bool,
        backTranslationError: String?,
        copiedPreview: Bool,
        canUseAiRegisterCalibration: Bool,
        backTargetLanguage: TranslationTargetLanguage,
        localeCode: String,
        streamSnapshot: ComposeStreamingSessionSnapshot = .empty,
        onSelectRegister: @escaping (ComposeCulturalRegister) -> Void,
        onVerifyMeaning: @escaping () -> Void,
        onClearBackTranslation: @escaping () -> Void,
        onStopStream: @escaping () -> Void = {},
        onReenforceGlossary: @escaping () -> Void = {},
        onSaveGlossaryTerm: @escaping (String, String) -> Void = { _, _ in },
        onReplace: @escaping (ComposeCrossLangPreviewData) -> Void,
        onInsertBilingual: @escaping (ComposeCrossLangPreviewData) -> Void,
        onCopy: @escaping (ComposeCrossLangPreviewData) -> Void,
        onClose: @escaping () -> Void
    ) {
        self.targetLanguage = targetLanguage
        self.selectedEngine = selectedEngine
        self.isLocalEndpoint = isLocalEndpoint
        self.endpointHost = endpointHost
        self.selectedRegister = selectedRegister
        self.isTranslating = isTranslating
        self.translationError = translationError
        self.preview = preview
        self.backTranslation = backTranslation
        self.isBackTranslating = isBackTranslating
        self.backTranslationError = backTranslationError
        self.copiedPreview = copiedPreview
        self.canUseAiRegisterCalibration = canUseAiRegisterCalibration
        self.backTargetLanguage = backTargetLanguage
        self.localeCode = localeCode
        self.streamSnapshot = streamSnapshot
        self.onSelectRegister = onSelectRegister
        self.onVerifyMeaning = onVerifyMeaning
        self.onClearBackTranslation = onClearBackTranslation
        self.onStopStream = onStopStream
        self.onReenforceGlossary = onReenforceGlossary
        self.onSaveGlossaryTerm = onSaveGlossaryTerm
        self.onReplace = onReplace
        self.onInsertBilingual = onInsertBilingual
        self.onCopy = onCopy
        self.onClose = onClose
    }

    private var activeTarget: TranslationTargetLanguage {
        preview?.targetLanguage ?? targetLanguage
    }

    private var activeEngine: TranslationEngine {
        preview?.engine ?? selectedEngine
    }

    private var activeIsLocal: Bool {
        preview?.isLocalAI ?? isLocalEndpoint
    }

    private var activeHost: String {
        let host = preview?.endpointHost ?? endpointHost
        return host.isEmpty ? "AI" : host
    }

    private var privacyAccentColor: Color {
        if activeEngine == .system {
            return palette.accentOtp
        } else if activeIsLocal {
            return palette.accentSuccess
        } else {
            return palette.accentWarning
        }
    }

    package var body: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(
                top: PlumeMetrics.space3,
                leading: PlumeMetrics.space3,
                bottom: PlumeMetrics.space3,
                trailing: PlumeMetrics.space3
            ),
            elevation: .card,
            accentBarColor: privacyAccentColor
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                headerRow

                ScrollView(.vertical) {
                    VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                        culturalRegisterStrip

                        if activeEngine == .system && !isTranslating {
                            HStack(spacing: 5) {
                                Image(systemName: "info.circle")
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(palette.inkTertiary)
                                Text(ComposeCrossLangL10n.string("compose.crosslang.register.offline_note", localeCode: localeCode))
                                    .plumeFont(PlumeTypography.timestamp)
                                    .foregroundStyle(palette.inkTertiary)
                                    .lineLimit(2)
                            }
                        }

                        if isTranslating {
                            if activeEngine == .ai && streamSnapshot.phase == .streamingForward {
                                ComposeStreamingForwardLiveView(
                                    snapshot: streamSnapshot,
                                    localeCode: localeCode,
                                    onStop: onStopStream
                                )
                            } else {
                                loadingStateRow
                            }
                        } else if let err = translationError {
                            errorStateRow(err)
                        } else if let preview {
                            translatedPreviewSection(preview)
                            if activeEngine == .ai {
                                ComposeGlossaryComplianceStripView(
                                    items: streamSnapshot.glossaryCompliance,
                                    isStreaming: false,
                                    saveFeedback: streamSnapshot.glossarySaveFeedback,
                                    localeCode: localeCode,
                                    onReenforceGlossary: onReenforceGlossary,
                                    onSaveGlossaryTerm: onSaveGlossaryTerm
                                )
                            }
                            factualPreservationStrip(preview.factCheckWarnings)
                            backTranslationSection(preview)
                            if activeEngine == .ai && (
                                streamSnapshot.telemetry.hasMetrics
                                    || !streamSnapshot.forwardReasoning.isEmpty
                                    || streamSnapshot.wasCanceled
                            ) {
                                ComposeStreamingTelemetryRowView(
                                    isStreaming: false,
                                    isReasoningActive: false,
                                    wasCanceled: streamSnapshot.wasCanceled,
                                    telemetry: streamSnapshot.telemetry,
                                    localeCode: localeCode,
                                    onStop: onStopStream
                                )
                                ComposeStreamingReasoningDisclosureView(
                                    titleKey: "compose.stream_tr.reasoning.forward_title",
                                    reasoningText: streamSnapshot.forwardReasoning,
                                    isActive: false,
                                    localeCode: localeCode
                                )
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(minHeight: 112, maxHeight: 185)

                if !isTranslating, translationError == nil, let preview {
                    actionButtonsRow(preview)
                }
            }
        }
        .onDisappear {
            if streamSnapshot.isActive {
                onStopStream()
            }
        }
    }

    // MARK: - Header & Register Strip

    private var headerRow: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "globe.badge.chevron.backward")
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(palette.accentPrimary)

            Text(ComposeCrossLangL10n.format(
                "compose.crosslang.studio.title",
                localeCode: localeCode,
                activeTarget.nativeName
            ))
            .plumeFont(PlumeTypography.caption)
            .fontWeight(.semibold)
            .foregroundStyle(palette.inkPrimary)

            privacyBadge

            if preview?.isDemoTranslation == true {
                Text(ComposeCrossLangL10n.string("compose.crosslang.studio.demo_badge", localeCode: localeCode))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.accentAi)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2.5)
                    .background(palette.accentAiSoft)
                    .clipShape(Capsule())
            }

            Spacer()

            PlumeIconButton(
                systemImage: "xmark",
                size: 22,
                iconSize: 10,
                helpText: ComposeCrossLangL10n.string("compose.crosslang.action.close", localeCode: localeCode)
            ) {
                onClose()
            }
        }
    }

    @ViewBuilder
    private var privacyBadge: some View {
        if activeEngine == .system {
            Label(
                ComposeCrossLangL10n.string("compose.crosslang.badge.offline", localeCode: localeCode),
                systemImage: "lock.shield.fill"
            )
            .plumeFont(PlumeTypography.sectionHeader)
            .foregroundStyle(palette.accentOtp)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(palette.accentOtpSoft)
            .clipShape(Capsule())
        } else if activeIsLocal {
            Label(
                ComposeCrossLangL10n.format("compose.crosslang.badge.local_ai", localeCode: localeCode, activeHost),
                systemImage: "desktopcomputer"
            )
            .plumeFont(PlumeTypography.sectionHeader)
            .foregroundStyle(palette.accentSuccess)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(palette.accentSuccessSoft)
            .clipShape(Capsule())
        } else {
            Label(
                ComposeCrossLangL10n.format("compose.crosslang.badge.cloud_ai", localeCode: localeCode, activeHost),
                systemImage: "cloud"
            )
            .plumeFont(PlumeTypography.sectionHeader)
            .foregroundStyle(palette.accentWarning)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(palette.accentWarningSoft)
            .clipShape(Capsule())
        }
    }

    private var culturalRegisterStrip: some View {
        PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
            ForEach(ComposeCulturalRegister.allCases) { register in
                let isSelected = selectedRegister == register
                let etiquetteTag = register.localizedEtiquetteTag(for: activeTarget, localeCode: localeCode)
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        onSelectRegister(register)
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: register.sfSymbol)
                            .font(.system(size: 10, weight: .semibold))
                        Text(register.localizedTitle(localeCode: localeCode))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(isSelected ? .semibold : .medium)
                        if let etiquetteTag {
                            Text("· \(etiquetteTag)")
                                .plumeFont(PlumeTypography.timestamp)
                                .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkTertiary)
                        }
                    }
                    .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkSecondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(
                        Capsule()
                            .fill(isSelected ? palette.accentPrimarySoft : palette.surfaceSubtle)
                    )
                    .overlay(
                        Capsule()
                            .strokeBorder(
                                isSelected ? palette.accentPrimary.opacity(0.36) : palette.borderSubtle,
                                lineWidth: 1
                            )
                    )
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                .disabled(isTranslating || (!canUseAiRegisterCalibration && activeEngine == .system && !isSelected))
                .opacity((!canUseAiRegisterCalibration && activeEngine == .system && !isSelected) ? 0.65 : 1.0)
                .help(register.localizedSubtitle(localeCode: localeCode))
            }
        }
    }

    // MARK: - Loading & Error

    private var loadingStateRow: some View {
        HStack(spacing: PlumeMetrics.space2) {
            ProgressView()
                .controlSize(.small)
            Text(
                selectedEngine == .system
                    ? ComposeCrossLangL10n.string("compose.crosslang.loading_offline", localeCode: localeCode)
                    : ComposeCrossLangL10n.format(
                        "compose.crosslang.loading_ai",
                        localeCode: localeCode,
                        selectedRegister.localizedTitle(localeCode: localeCode),
                        endpointHost.isEmpty ? "AI" : endpointHost
                    )
            )
            .plumeFont(PlumeTypography.caption)
            .foregroundStyle(palette.inkSecondary)
        }
        .padding(.vertical, PlumeMetrics.space1)
    }

    private func errorStateRow(_ message: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 12))
                .foregroundStyle(palette.accentWarning)
            Text(message)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(3)
        }
        .padding(.vertical, PlumeMetrics.space1)
    }

    // MARK: - Translated Content & Fact Check

    @ViewBuilder
    private func translatedPreviewSection(_ preview: ComposeCrossLangPreviewData) -> some View {
        if let translatedSubject = preview.translatedSubject,
           !translatedSubject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            Text(ComposeCrossLangL10n.format(
                "compose.crosslang.subject_prefix",
                localeCode: localeCode,
                translatedSubject
            ))
            .plumeFont(PlumeTypography.rowSubjectUnread)
            .foregroundStyle(palette.inkPrimary)
            .textSelection(.enabled)
            .lineLimit(2)
        }

        Text(preview.translatedBody)
            .plumeFont(PlumeTypography.callout)
            .foregroundStyle(palette.inkPrimary)
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            .padding(PlumeMetrics.space2 + 2)
            .background(palette.canvasDetail.opacity(palette.isDark ? 0.72 : 0.90))
            .clipShape(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm))
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .strokeBorder(palette.borderSubtle, lineWidth: 1)
            )
    }

    @ViewBuilder
    private func factualPreservationStrip(_ warnings: [String]) -> some View {
        let hasWarnings = !warnings.isEmpty
        HStack(spacing: 6) {
            Image(systemName: hasWarnings ? "exclamationmark.triangle.fill" : "checkmark.shield.fill")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(hasWarnings ? palette.accentWarning : palette.accentSuccess)

            if hasWarnings {
                Text(ComposeCrossLangL10n.format(
                    "compose.crosslang.facts.warn",
                    localeCode: localeCode,
                    Int64(warnings.count),
                    warnings.joined(separator: ", ")
                ))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(2)
            } else {
                Text(ComposeCrossLangL10n.string("compose.crosslang.facts.pass", localeCode: localeCode))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.accentSuccess)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .fill(hasWarnings ? palette.accentWarningSoft : palette.accentSuccessSoft)
        )
    }

    // MARK: - AI Back-Translation Verification

    @ViewBuilder
    private func backTranslationSection(_ preview: ComposeCrossLangPreviewData) -> some View {
        if isBackTranslating {
            if streamSnapshot.phase == .streamingBackTranslation {
                ComposeStreamingBackTranslationLiveView(
                    snapshot: streamSnapshot,
                    backTargetLanguage: backTargetLanguage,
                    localeCode: localeCode,
                    onStop: onStopStream
                )
            } else {
                HStack(spacing: PlumeMetrics.space2) {
                    ProgressView()
                        .controlSize(.small)
                    Text(ComposeCrossLangL10n.format(
                        "compose.crosslang.back.loading",
                        localeCode: localeCode,
                        backTargetLanguage.nativeName
                    ))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    Spacer()
                }
                .padding(PlumeMetrics.space2)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .fill(palette.surfaceSubtle)
                )
            }
        } else if let backError = backTranslationError {
            HStack(spacing: 6) {
                Image(systemName: "exclamationmark.circle.fill")
                    .font(.system(size: 11.5))
                    .foregroundStyle(palette.accentWarning)
                Text(backError)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(2)
                Spacer()
                verifyButton(isRerun: true)
            }
            .padding(PlumeMetrics.space2)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(palette.accentWarningSoft.opacity(0.65))
            )
        } else if let verified = backTranslation {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.triangle.2.circlepath.circle.fill")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(palette.accentAi)
                    Text(ComposeCrossLangL10n.format(
                        "compose.crosslang.back.header",
                        localeCode: localeCode,
                        verified.backTargetLanguage.nativeName
                    ))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)

                    if let verdict = streamSnapshot.backVerdict {
                        ComposeBackTranslationVerdictPillView(
                            verdict: verdict,
                            localeCode: localeCode
                        )
                    }

                    if verified.isDemo {
                        Text(ComposeCrossLangL10n.string("compose.crosslang.studio.demo_badge", localeCode: localeCode))
                            .plumeFont(PlumeTypography.sectionHeader)
                            .foregroundStyle(palette.accentAi)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(palette.accentAiSoft)
                            .clipShape(Capsule())
                    }

                    Spacer()

                    verifyButton(isRerun: true)

                    Button {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                            onClearBackTranslation()
                        }
                    } label: {
                        Text(ComposeCrossLangL10n.string("compose.crosslang.back.hide", localeCode: localeCode))
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkTertiary)
                    }
                    .buttonStyle(.plain)
                }

                ComposeStreamingReasoningDisclosureView(
                    titleKey: "compose.stream_tr.reasoning.back_title",
                    reasoningText: streamSnapshot.backReasoning,
                    isActive: false,
                    localeCode: localeCode
                )

                if let backSubj = verified.backTranslatedSubject,
                   !backSubj.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text(ComposeCrossLangL10n.format(
                        "compose.crosslang.subject_prefix",
                        localeCode: localeCode,
                        backSubj
                    ))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                    .textSelection(.enabled)
                    .lineLimit(2)
                }

                Text(verified.backTranslatedBody)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(PlumeMetrics.space2 + 1)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(palette.surfaceSubtle)
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .strokeBorder(palette.accentAi.opacity(0.24), lineWidth: 1)
            )
        } else {
            HStack(spacing: 6) {
                Image(systemName: "arrow.uturn.left.circle")
                    .font(.system(size: 11))
                    .foregroundStyle(palette.inkTertiary)
                Text(ComposeCrossLangL10n.format(
                    "compose.crosslang.back.prompt_hint",
                    localeCode: localeCode,
                    backTargetLanguage.nativeName
                ))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)
                .lineLimit(2)
                Spacer(minLength: 4)
            }
        }
    }

    private func verifyButton(isRerun: Bool) -> some View {
        Button {
            onVerifyMeaning()
        } label: {
            HStack(spacing: 4) {
                Image(systemName: isRerun ? "arrow.clockwise" : "checkmark.bubble.fill")
                    .font(.system(size: 10, weight: .semibold))
                Text(ComposeCrossLangL10n.string(
                    isRerun ? "compose.crosslang.back.rerun" : "compose.crosslang.back.cta",
                    localeCode: localeCode
                ))
            }
            .plumeFont(PlumeTypography.caption)
            .fontWeight(.medium)
            .foregroundStyle(palette.accentAi)
            .padding(.horizontal, 9)
            .padding(.vertical, 4.5)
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
    }

    // MARK: - Bottom Action Row

    private func actionButtonsRow(_ preview: ComposeCrossLangPreviewData) -> some View {
        HStack(spacing: PlumeMetrics.space2) {
            Button {
                onReplace(preview)
            } label: {
                Text(ComposeCrossLangL10n.string("compose.crosslang.action.replace", localeCode: localeCode))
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
                onInsertBilingual(preview)
            } label: {
                Text(ComposeCrossLangL10n.string("compose.crosslang.action.bilingual", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary)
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
                onCopy(preview)
            } label: {
                HStack(spacing: 4) {
                    if copiedPreview {
                        Image(systemName: "checkmark")
                            .font(.system(size: 10, weight: .bold))
                    }
                    Text(ComposeCrossLangL10n.string(
                        copiedPreview ? "compose.crosslang.action.copied" : "compose.crosslang.action.copy",
                        localeCode: localeCode
                    ))
                }
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.medium)
                .foregroundStyle(copiedPreview ? palette.accentSuccess : palette.inkSecondary)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .fill(copiedPreview ? palette.accentSuccessSoft : palette.surfaceSubtle)
                )
                .overlay(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .strokeBorder(
                            copiedPreview ? palette.accentSuccess.opacity(0.32) : palette.borderSubtle,
                            lineWidth: 1
                        )
                )
            }
            .buttonStyle(PlumePressButtonStyle())

            Spacer()

            if backTranslation == nil && !isBackTranslating {
                verifyButton(isRerun: false)
            }
        }
        .padding(.top, 2)
    }
}
