import PlumeAppCore
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// 780×560 Atelier sheet for drafting cross-language email replies grounded in verified image OCR facts,
/// with side-by-side back-translation verification, live OCR Fact Guard, and 1-click Open in Compose handoff.
struct ReaderImageAiReplySheetView: View {
    let filename: String
    let ocrText: String
    let isAiEnabled: Bool
    let isDemoActive: Bool
    let localeCode: String

    @Binding var state: ReaderImageAiDecoderState

    let onGenerate: () -> Void
    let onCopyReply: (_ text: String) -> Void
    let onOpenInCompose: () -> Void
    let onOpenAiSettings: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var didCopyReply = false
    @State private var copyResetTask: Task<Void, Never>?

    private var canGenerate: Bool { isAiEnabled || isDemoActive }
    private var nativeLanguage: TranslationTargetLanguage {
        TranslationTargetLanguage.from(code: localeCode)
    }

    private func s(_ key: String) -> String {
        ReaderImageAiL10n.string(key, localeCode: localeCode)
    }

    private func sf(_ key: String, _ args: CVarArg...) -> String {
        String(
            format: ReaderImageAiL10n.string(key, localeCode: localeCode),
            locale: Locale(identifier: localeCode),
            arguments: args
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)

            HStack(spacing: 0) {
                leftControlsColumn
                    .frame(width: 264)
                Divider().overlay(palette.borderSubtle)
                rightDraftColumn
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            Divider().overlay(palette.borderSubtle)
            footerBar
        }
        .frame(width: 780, height: 560)
        .background(palette.canvasDetail)
        .onAppear {
            if canGenerate && state.replyDraft == nil && !state.isGeneratingReply {
                onGenerate()
            }
        }
        .onDisappear {
            copyResetTask?.cancel()
            copyResetTask = nil
        }
    }

    // MARK: - Header & Footer

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "text.bubble.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 1.5) {
                Text(s("img_ai.reply.title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                Text("\(s("img_ai.reply.subtitle")) · \(filename)")
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer(minLength: PlumeMetrics.space2)

            Button { dismiss() } label: {
                Text(s("img_ai.reply.close"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.canvasDetail)
    }

    private var footerBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            if !canGenerate {
                HStack(spacing: 6) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 11))
                        .foregroundStyle(palette.accentAi)
                    Text(s("img_ai.reply.ai_disabled"))
                        .font(.system(size: 10.5))
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)
                    Button(s("img_ai.state.open_ai_settings")) {
                        onOpenAiSettings()
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                }
            }

            Spacer(minLength: PlumeMetrics.space2)

            Button {
                guard let draft = state.replyDraft else { return }
                onCopyReply("\(draft.subject)\n\n\(draft.body)")
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    didCopyReply = true
                }
                copyResetTask?.cancel()
                copyResetTask = Task { @MainActor in
                    try? await Task.sleep(for: .seconds(1.6))
                    guard !Task.isCancelled else { return }
                    PlumeMotion.perform(PlumeMotion.hover, reduceMotion: reduceMotion) {
                        didCopyReply = false
                    }
                }
            } label: {
                Label(
                    s(didCopyReply ? "img_ai.reply.copied" : "img_ai.reply.copy"),
                    systemImage: didCopyReply ? "checkmark" : "doc.on.doc"
                )
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.medium)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(state.replyDraft == nil)

            Button {
                onOpenInCompose()
            } label: {
                Label(s("img_ai.reply.open_compose"), systemImage: "paperplane.fill")
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .disabled(state.replyDraft == nil)
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.surfaceCard)
    }

    // MARK: - Left Controls Column

    private var leftControlsColumn: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(s("img_ai.reply.intent_label"))
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)

                    ForEach(ReaderImageReplyIntent.allCases) { intent in
                        let isActive = state.replyIntent == intent
                        Button {
                            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                                state.replyIntent = intent
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: intent.systemImage)
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundStyle(isActive ? palette.accentPrimary : palette.inkSecondary)
                                Text(intent.localizedTitle(localeCode: localeCode))
                                    .font(.system(size: 11, weight: isActive ? .semibold : .medium))
                                    .foregroundStyle(palette.inkPrimary)
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 6)
                            .background(
                                PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                                    .fill(isActive ? palette.accentPrimarySoft : palette.surfaceSubtle.opacity(0.6))
                            )
                            .overlay(
                                PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                                    .strokeBorder(isActive ? palette.accentPrimary.opacity(0.42) : palette.borderSubtle, lineWidth: 0.75)
                            )
                        }
                        .buttonStyle(.plain)
                        .focusEffectDisabled()
                    }
                }

                VStack(alignment: .leading, spacing: 5) {
                    Text(s("img_ai.reply.tone_label"))
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)

                    PlumeFlowLayout(horizontalSpacing: 5, verticalSpacing: 5) {
                        ForEach(ReaderImageReplyTone.allCases) { tone in
                            let isActive = state.replyTone == tone
                            Button {
                                state.replyTone = tone
                            } label: {
                                Text(tone.localizedTitle(localeCode: localeCode))
                                    .font(.system(size: 10.5, weight: isActive ? .semibold : .medium))
                                    .foregroundStyle(isActive ? palette.inkOnAccent : palette.inkSecondary)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(Capsule().fill(isActive ? palette.accentPrimary : palette.surfaceSubtle))
                            }
                            .buttonStyle(.plain)
                            .focusEffectDisabled()
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(s("img_ai.reply.lang_label"))
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)

                    Picker("", selection: $state.replyTargetLanguage) {
                        ForEach(TranslationTargetLanguage.allCases) { lang in
                            Text(lang.nativeName).tag(lang)
                        }
                    }
                    .labelsHidden()
                    .controlSize(.small)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(s("img_ai.reply.note_label"))
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)

                    TextField(s("img_ai.reply.note_placeholder"), text: $state.replyUserNote, axis: .vertical)
                        .textFieldStyle(.plain)
                        .font(.system(size: 11))
                        .lineLimit(2...4)
                        .padding(6)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.surfaceSubtle))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).strokeBorder(palette.borderSubtle, lineWidth: 0.75))
                }

                Button {
                    onGenerate()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 11, weight: .semibold))
                        Text(s(state.replyDraft == nil ? "img_ai.reply.generate" : "img_ai.reply.regenerate"))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.semibold)
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .disabled(state.isGeneratingReply || !canGenerate)
            }
            .padding(PlumeMetrics.space3)
        }
        .background(palette.surfaceCard.opacity(0.65))
    }

    // MARK: - Right Draft & Verification Column

    @ViewBuilder
    private var rightDraftColumn: some View {
        if state.isGeneratingReply {
            VStack(spacing: PlumeMetrics.space2) {
                ProgressView().controlSize(.regular)
                Text(s("img_ai.reply.generating"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let error = state.replyErrorMessage {
            VStack(spacing: PlumeMetrics.space2) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(palette.accentDanger)
                Text(error)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.accentDanger)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, PlumeMetrics.space4)
                Button(s("img_ai.state.error_retry")) {
                    onGenerate()
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let draft = state.replyDraft {
            let liveGuard = ReaderImageAiEngine.evaluateOcrFactGuard(
                ocrText: ocrText,
                outputText: "\(draft.subject)\n\(draft.body)"
            )

            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(s("img_ai.reply.subject_label"))
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(palette.inkTertiary)
                        TextField("", text: Binding(
                            get: { state.replyDraft?.subject ?? "" },
                            set: { state.replyDraft?.subject = $0 }
                        ))
                        .textFieldStyle(.plain)
                        .font(.system(size: 12, weight: .medium))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.surfaceCard))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).strokeBorder(palette.borderSubtle, lineWidth: 1))
                    }

                    VStack(alignment: .leading, spacing: 3) {
                        Text(sf("img_ai.reply.body_label", draft.targetLanguage.nativeName))
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(palette.inkTertiary)
                        TextEditor(text: Binding(
                            get: { state.replyDraft?.body ?? "" },
                            set: { state.replyDraft?.body = $0 }
                        ))
                        .font(.system(size: 11.5))
                        .scrollContentBackground(.hidden)
                        .padding(6)
                        .frame(minHeight: 185, maxHeight: 230)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                    }

                    if !draft.backTranslation.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 4) {
                                Image(systemName: "character.bubble")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(palette.accentAi)
                                Text(sf("img_ai.reply.back_translation_title", nativeLanguage.nativeName))
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundStyle(palette.inkPrimary)
                            }
                            Text(draft.backTranslation)
                                .font(.system(size: 11))
                                .foregroundStyle(palette.inkSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                                .textSelection(.enabled)
                        }
                        .padding(PlumeMetrics.space2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft.opacity(0.45)))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.accentAi.opacity(0.22), lineWidth: 0.75))
                    }

                    factGuardBanner(liveGuard)
                }
                .padding(PlumeMetrics.space3)
            }
        } else {
            VStack(spacing: PlumeMetrics.space2 + 2) {
                Image(systemName: "envelope.open.fill")
                    .font(.system(size: 22, weight: .medium))
                    .foregroundStyle(palette.accentAi)
                Text(s("img_ai.reply.empty_prompt"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 280)
                Button(s("img_ai.reply.generate")) {
                    onGenerate()
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .disabled(!canGenerate)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func factGuardBanner(_ guardReport: ReaderImageFactGuardReport) -> some View {
        let isClean = guardReport.isClean
        return HStack(spacing: 6) {
            Image(systemName: isClean ? "checkmark.shield.fill" : "exclamationmark.triangle.fill")
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(isClean ? palette.accentSuccess : palette.accentWarning)
            Text(s(isClean ? "img_ai.reply.fact_ok" : "img_ai.reply.fact_warn"))
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(isClean ? palette.accentSuccess : palette.accentWarning)
            Spacer(minLength: 0)
            if !guardReport.inventedTokens.isEmpty {
                Text(guardReport.inventedTokens.prefix(3).joined(separator: ", "))
                    .font(.system(size: 10))
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }
        }
        .padding(PlumeMetrics.space2)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle.opacity(0.75)))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 0.75))
    }
}
