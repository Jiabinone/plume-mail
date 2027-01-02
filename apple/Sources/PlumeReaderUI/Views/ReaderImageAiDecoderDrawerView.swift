import PlumeAppCore
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// Collapsible 340pt Atelier right-hand inspector drawer inside `ReaderImageLightboxSheetView`
/// displaying on-device Apple Vision OCR results, AI bilingual brief, Fact Guard, and segmented translation.
struct ReaderImageAiDecoderDrawerView: View {
    let filename: String
    let transcript: ReaderImageOcrTranscript?
    let report: ReaderImageAiDecodeReport?
    let hasLoadedPayload: Bool
    let isRunningOcr: Bool
    let isRunningAi: Bool
    let errorMessage: String?
    let isAiEnabled: Bool
    let isDemoActive: Bool
    let localeCode: String

    @Binding var targetLanguage: TranslationTargetLanguage
    @Binding var displayMode: ReaderImageBlockDisplayMode
    @Binding var hoveredOcrBlockId: String?
    @Binding var selectedOcrBlockId: String?

    let onRegenerate: () -> Void
    let onRescanOcr: () -> Void
    let onOpenReplyStudio: () -> Void
    let onOpenAiSettings: () -> Void
    let onCopyText: (_ text: String, _ feedback: String) -> Void
    let onClose: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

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
            drawerHeader
            Divider().overlay(palette.borderSubtle)
            privacyAndStatusStrip
            Divider().overlay(palette.borderSubtle)

            drawerContent
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            if shouldShowFooter {
                Divider().overlay(palette.borderSubtle)
                stickyFooterBar
            }
        }
        .frame(width: 340)
        .background(palette.canvasDetail)
    }

    private var shouldShowFooter: Bool {
        report != nil || (transcript != nil && !(transcript?.isEmpty ?? true))
    }

    // MARK: - Header & Privacy Strip

    private var drawerHeader: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: report?.visualKind.systemImage ?? "sparkles")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.accentAi)

            Text(s("img_ai.drawer.title"))
                .plumeFont(PlumeTypography.cardTitle)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)

            Spacer(minLength: PlumeMetrics.space1)

            Menu {
                ForEach(TranslationTargetLanguage.allCases) { lang in
                    Button {
                        targetLanguage = lang
                    } label: {
                        HStack {
                            Text(lang.nativeName)
                            if lang == targetLanguage {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "globe")
                        .font(.system(size: 10, weight: .semibold))
                    Text(targetLanguage.nativeName)
                        .font(.system(size: 11, weight: .medium))
                        .lineLimit(1)
                }
                .foregroundStyle(palette.inkPrimary)
                .padding(.horizontal, 7)
                .padding(.vertical, 3.5)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.surfaceSubtle))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).strokeBorder(palette.borderSubtle, lineWidth: 0.75))
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .help(s("img_ai.drawer.target_lang_help"))

            PlumeIconButton(
                systemImage: "arrow.clockwise",
                isDisabled: !hasLoadedPayload || isRunningOcr || isRunningAi,
                size: 24,
                iconSize: 10.5,
                helpText: s("img_ai.drawer.regenerate_help"),
                accessibilityLabelText: s("img_ai.drawer.regenerate")
            ) {
                onRegenerate()
            }

            PlumeIconButton(
                systemImage: "xmark",
                size: 24,
                iconSize: 10,
                helpText: s("img_ai.drawer.close"),
                accessibilityLabelText: s("img_ai.drawer.close")
            ) {
                onClose()
            }
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, PlumeMetrics.space2)
        .background(palette.surfaceCard)
    }

    private var privacyAndStatusStrip: some View {
        HStack(spacing: 6) {
            Image(systemName: "lock.shield")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(palette.accentSuccess)
            Text(s("img_ai.drawer.privacy_badge"))
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(1)

            Spacer(minLength: 4)

            if let report {
                if report.isDemo {
                    badgePill(s("img_ai.drawer.badge_demo"), icon: "sparkles", fg: palette.accentWarning, bg: palette.accentWarningSoft)
                } else if report.fromCache {
                    badgePill(s("img_ai.drawer.badge_cached"), icon: "bolt.fill", fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                }
            }
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, 6)
        .background(palette.surfaceSubtle.opacity(0.65))
    }

    // MARK: - Main Content States

    @ViewBuilder
    private var drawerContent: some View {
        if !hasLoadedPayload {
            centeredStateCard(
                icon: "photo",
                iconColor: palette.inkTertiary,
                title: s("img_ai.state.waiting_image"),
                subtitle: nil,
                actionTitle: nil,
                action: nil
            )
        } else if isRunningOcr {
            loadingStateView(s("img_ai.state.running_ocr"))
        } else if isRunningAi {
            loadingStateView(s("img_ai.state.running_ai"))
        } else if let errorMessage, report == nil {
            centeredStateCard(
                icon: "exclamationmark.triangle.fill",
                iconColor: palette.accentWarning,
                title: errorMessage,
                subtitle: nil,
                actionTitle: s("img_ai.state.error_retry"),
                action: onRegenerate
            )
        } else if let transcript, transcript.isEmpty {
            centeredStateCard(
                icon: "text.viewfinder",
                iconColor: palette.inkSecondary,
                title: s("img_ai.state.empty_ocr_title"),
                subtitle: s("img_ai.state.empty_ocr_subtitle"),
                actionTitle: s("img_ai.state.rescan_ocr"),
                action: onRescanOcr
            )
        } else if let report {
            reportScrollView(report)
        } else if let transcript, !isAiEnabled && !isDemoActive {
            aiDisabledLocalOcrView(transcript)
        } else {
            loadingStateView(s("img_ai.state.running_ocr"))
        }
    }

    private func loadingStateView(_ message: String) -> some View {
        VStack(spacing: PlumeMetrics.space2 + 2) {
            ProgressView().controlSize(.regular)
            Text(message)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .multilineTextAlignment(.center)
        }
        .padding(PlumeMetrics.space5)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func centeredStateCard(
        icon: String,
        iconColor: Color,
        title: String,
        subtitle: String?,
        actionTitle: String?,
        action: (() -> Void)?
    ) -> some View {
        VStack(spacing: PlumeMetrics.space2 + 2) {
            Image(systemName: icon)
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(iconColor)
            Text(title)
                .plumeFont(PlumeTypography.cardTitle)
                .foregroundStyle(palette.inkPrimary)
                .multilineTextAlignment(.center)
            if let subtitle {
                Text(subtitle)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .multilineTextAlignment(.center)
            }
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    .padding(.top, 2)
            }
        }
        .padding(PlumeMetrics.space5)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Decoded Report

    private func reportScrollView(_ report: ReaderImageAiDecodeReport) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                executiveBriefCard(report)
                factGuardCard(report.factGuard)

                if !report.facts.isEmpty {
                    extractedFactsSection(report.facts)
                }

                if !report.blocks.isEmpty {
                    segmentedBlocksSection(report.blocks)
                }
            }
            .padding(PlumeMetrics.space3)
        }
    }

    private func executiveBriefCard(_ report: ReaderImageAiDecodeReport) -> some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: 6) {
                badgePill(
                    report.visualKind.localizedTitle(localeCode: localeCode),
                    icon: report.visualKind.systemImage,
                    fg: palette.accentAi,
                    bg: palette.accentAiSoft
                )
                Spacer()
                Text(s("img_ai.section.brief"))
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(palette.inkTertiary)
            }

            Text(report.headline)
                .plumeFont(PlumeTypography.cardTitle)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)

            Text(report.summary)
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)

            if !report.keyTakeaways.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(Array(report.keyTakeaways.enumerated()), id: \.offset) { _, point in
                        HStack(alignment: .top, spacing: 6) {
                            Text("•")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(palette.accentAi)
                            Text(point)
                                .font(.system(size: 11.5))
                                .foregroundStyle(palette.inkPrimary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .padding(.top, 2)
            }
        }
        .padding(PlumeMetrics.space3)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func factGuardCard(_ guardReport: ReaderImageFactGuardReport) -> some View {
        let isClean = guardReport.isClean
        let fg = isClean ? palette.accentSuccess : palette.accentWarning
        let bg = isClean ? palette.accentSuccessSoft : palette.accentWarningSoft
        let title = isClean
            ? sf("img_ai.fact_guard.clean", Int64(guardReport.checkedTokens.count))
            : sf("img_ai.fact_guard.warning", Int64(guardReport.inventedTokens.count))

        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Image(systemName: isClean ? "checkmark.shield.fill" : "exclamationmark.triangle.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(fg)
                Text(title)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(fg)
                Spacer(minLength: 0)
            }
            if !isClean && !guardReport.inventedTokens.isEmpty {
                Text(sf("img_ai.fact_guard.invented_prefix", guardReport.inventedTokens.prefix(4).joined(separator: ", ")))
                    .font(.system(size: 10.5))
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(2)
            }
        }
        .padding(.horizontal, PlumeMetrics.space2 + 2)
        .padding(.vertical, 7)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(bg.opacity(0.65)))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(fg.opacity(0.28), lineWidth: 0.75))
    }

    private func extractedFactsSection(_ facts: [ReaderImageExtractedFact]) -> some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            Text(s("img_ai.section.facts"))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkTertiary)

            PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                ForEach(facts) { fact in
                    Button {
                        onCopyText(fact.value, sf("img_ai.feedback.copied_fact", fact.value))
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: fact.kind.systemImage)
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(fact.verifiedInOcr ? palette.accentPrimary : palette.accentWarning)
                            VStack(alignment: .leading, spacing: 0.5) {
                                Text(fact.label)
                                    .font(.system(size: 9.5, weight: .medium))
                                    .foregroundStyle(palette.inkTertiary)
                                    .lineLimit(1)
                                Text(fact.value)
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(palette.inkPrimary)
                                    .lineLimit(1)
                            }
                            Image(systemName: fact.verifiedInOcr ? "checkmark.circle.fill" : "questionmark.circle")
                                .font(.system(size: 9.5))
                                .foregroundStyle(fact.verifiedInOcr ? palette.accentSuccess : palette.accentWarning)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 0.75))
                    }
                    .buttonStyle(PlumePressButtonStyle())
                    .help(s(fact.verifiedInOcr ? "img_ai.fact.verified_help" : "img_ai.fact.unverified_help"))
                }
            }
        }
    }

    private func segmentedBlocksSection(_ blocks: [ReaderImageTranslatedBlock]) -> some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: 6) {
                Text(s("img_ai.section.ocr_blocks"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkTertiary)
                Spacer()
                HStack(spacing: 2) {
                    ForEach(ReaderImageBlockDisplayMode.allCases) { mode in
                        let active = displayMode == mode
                        Button {
                            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                                displayMode = mode
                            }
                        } label: {
                            Text(mode.localizedTitle(localeCode: localeCode))
                                .font(.system(size: 10, weight: active ? .semibold : .medium))
                                .foregroundStyle(active ? palette.inkOnAccent : palette.inkSecondary)
                                .padding(.horizontal, 6.5)
                                .padding(.vertical, 3)
                                .background(Capsule().fill(active ? palette.accentPrimary : Color.clear))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(2)
                .background(Capsule().fill(palette.surfaceSubtle))
            }

            VStack(spacing: PlumeMetrics.space2) {
                ForEach(blocks) { block in
                    ocrBlockCard(block)
                }
            }
        }
    }

    private func hasBoundingBox(for blockId: String) -> Bool {
        transcript?.blocks.first(where: { $0.id == blockId })?.boundingBox != nil
    }

    private func ocrBlockCard(_ block: ReaderImageTranslatedBlock) -> some View {
        let copyText: String = switch displayMode {
        case .original: block.originalText
        case .translated: block.translatedText
        case .bilingual: "\(block.originalText)\n\(block.translatedText)"
        }
        let isSelected = selectedOcrBlockId == block.id
        let isHovered = hoveredOcrBlockId == block.id
        let hasBox = hasBoundingBox(for: block.id)

        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 5) {
                Text("#\(block.index + 1)")
                    .font(.system(size: 10, weight: .semibold).monospacedDigit())
                    .foregroundStyle(isSelected || isHovered ? palette.accentAi : palette.inkTertiary)
                if hasBox {
                    Image(systemName: "viewfinder")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(isSelected || isHovered ? palette.accentAi : palette.inkTertiary.opacity(0.8))
                }
                Spacer()
                Button {
                    onCopyText(copyText, sf("img_ai.feedback.copied_block", Int64(block.index + 1)))
                } label: {
                    Image(systemName: "doc.on.doc")
                        .font(.system(size: 10))
                        .foregroundStyle(palette.inkSecondary)
                }
                .buttonStyle(.plain)
                .help(s("img_ai.action.copy_block"))
            }

            if displayMode == .bilingual || displayMode == .original {
                Text(block.originalText)
                    .font(.system(size: 11.5))
                    .foregroundStyle(displayMode == .bilingual ? palette.inkSecondary : palette.inkPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }

            if displayMode == .bilingual {
                Divider().overlay(palette.borderSubtle.opacity(0.6))
            }

            if displayMode == .bilingual || displayMode == .translated {
                Text(block.translatedText)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(palette.inkPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
        }
        .padding(PlumeMetrics.space2 + 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .fill(isSelected ? palette.accentAiSoft.opacity(palette.isDark ? 0.45 : 0.65) : palette.surfaceCard)
        )
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .strokeBorder(
                    isSelected
                        ? palette.accentAi
                        : (isHovered ? palette.accentAi.opacity(0.55) : palette.borderSubtle),
                    lineWidth: isSelected ? 1.5 : (isHovered ? 1.1 : 0.75)
                )
        )
        .contentShape(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm))
        .onHover { hovering in
            PlumeMotion.perform(PlumeMotion.hover, reduceMotion: reduceMotion) {
                if hovering {
                    hoveredOcrBlockId = block.id
                } else if hoveredOcrBlockId == block.id {
                    hoveredOcrBlockId = nil
                }
            }
        }
        .onTapGesture {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                selectedOcrBlockId = (selectedOcrBlockId == block.id) ? nil : block.id
            }
        }
    }

    // MARK: - AI Disabled Fallback (Local OCR Still Fully Available)

    private func aiDisabledLocalOcrView(_ transcript: ReaderImageOcrTranscript) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(palette.accentAi)
                        Text(s("img_ai.state.ai_disabled_title"))
                            .plumeFont(PlumeTypography.cardTitle)
                            .foregroundStyle(palette.inkPrimary)
                    }
                    Text(s("img_ai.state.ai_disabled_subtitle"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Button(s("img_ai.state.open_ai_settings")) {
                        onOpenAiSettings()
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                    .padding(.top, 2)
                }
                .padding(PlumeMetrics.space3)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.accentAiSoft.opacity(0.5)))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.accentAi.opacity(0.28), lineWidth: 0.75))

                Text(s("img_ai.section.raw_ocr"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkTertiary)

                ForEach(transcript.blocks) { block in
                    let isSelected = selectedOcrBlockId == block.id
                    let isHovered = hoveredOcrBlockId == block.id
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 5) {
                            Text("#\(block.index + 1)")
                                .font(.system(size: 10, weight: .semibold).monospacedDigit())
                                .foregroundStyle(isSelected || isHovered ? palette.accentAi : palette.inkTertiary)
                            if block.boundingBox != nil {
                                Image(systemName: "viewfinder")
                                    .font(.system(size: 9.5, weight: .semibold))
                                    .foregroundStyle(isSelected || isHovered ? palette.accentAi : palette.inkTertiary.opacity(0.8))
                            }
                            Spacer()
                            Button {
                                onCopyText(block.text, sf("img_ai.feedback.copied_block", Int64(block.index + 1)))
                            } label: {
                                Image(systemName: "doc.on.doc")
                                    .font(.system(size: 10))
                                    .foregroundStyle(palette.inkSecondary)
                            }
                            .buttonStyle(.plain)
                            .help(s("img_ai.action.copy_block"))
                        }
                        Text(block.text)
                            .font(.system(size: 12))
                            .foregroundStyle(palette.inkPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                            .textSelection(.enabled)
                    }
                    .padding(PlumeMetrics.space2 + 2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(isSelected ? palette.accentAiSoft.opacity(palette.isDark ? 0.45 : 0.65) : palette.surfaceCard)
                    )
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .strokeBorder(
                                isSelected
                                    ? palette.accentAi
                                    : (isHovered ? palette.accentAi.opacity(0.55) : palette.borderSubtle),
                                lineWidth: isSelected ? 1.5 : (isHovered ? 1.1 : 0.75)
                            )
                    )
                    .contentShape(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm))
                    .onHover { hovering in
                        PlumeMotion.perform(PlumeMotion.hover, reduceMotion: reduceMotion) {
                            if hovering {
                                hoveredOcrBlockId = block.id
                            } else if hoveredOcrBlockId == block.id {
                                hoveredOcrBlockId = nil
                            }
                        }
                    }
                    .onTapGesture {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                            selectedOcrBlockId = (selectedOcrBlockId == block.id) ? nil : block.id
                        }
                    }
                }
            }
            .padding(PlumeMetrics.space3)
        }
    }

    // MARK: - Sticky Footer

    private var stickyFooterBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            if let report {
                Button {
                    let md = ReaderImageAiEngine.exportBilingualMarkdown(
                        filename: filename,
                        report: report,
                        localeCode: localeCode
                    )
                    onCopyText(md, s("img_ai.feedback.copied_markdown"))
                } label: {
                    Label(s("img_ai.action.copy_markdown"), systemImage: "doc.on.doc")
                        .lineLimit(1)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))

                Spacer(minLength: 4)

                Button {
                    onOpenReplyStudio()
                } label: {
                    Label(s("img_ai.action.draft_reply"), systemImage: "paperplane.fill")
                        .lineLimit(1)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            } else if let transcript, !transcript.isEmpty {
                Spacer(minLength: 4)
                Button {
                    onCopyText(transcript.rawText, s("img_ai.feedback.copied_ocr"))
                } label: {
                    Label(s("img_ai.action.copy_ocr"), systemImage: "doc.on.doc")
                        .lineLimit(1)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, PlumeMetrics.space2)
        .background(palette.surfaceCard)
    }

    private func badgePill(_ text: String, icon: String, fg: Color, bg: Color) -> some View {
        HStack(spacing: 3.5) {
            Image(systemName: icon)
                .font(.system(size: 9.5, weight: .semibold))
            Text(text)
                .font(.system(size: 10, weight: .semibold))
                .lineLimit(1)
        }
        .foregroundStyle(fg)
        .padding(.horizontal, 6.5)
        .padding(.vertical, 2.5)
        .background(Capsule().fill(bg))
        .fixedSize(horizontal: true, vertical: false)
    }
}
