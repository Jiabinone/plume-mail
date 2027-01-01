import Foundation
import PlumeModels
import PlumeReaderKit
import SwiftUI

extension MessageDetailView {
    // MARK: - Attachments Strip

    func attachmentsStrip(_ detail: MessageDetail) -> some View {
        MessageAttachmentsStripView(detail: detail, store: store)
    }
}

private struct ReaderGalleryLightboxPresentation: Identifiable {
    let id = UUID()
    let index: Int
}

private struct MessageAttachmentsStripView: View {
    let detail: MessageDetail
    @Bindable var store: AppStore
    @State private var pendingRiskRequest: AttachmentRiskConfirmationRequest?
    @State private var lightboxPresentation: ReaderGalleryLightboxPresentation?

    private var imageItems: [ReaderImageItem] {
        ReaderImageGalleryEngine.extractImageItems(from: detail)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            if !imageItems.isEmpty {
                ReaderImageGalleryStripView(
                    detail: detail,
                    items: imageItems,
                    store: store
                ) { selectedIndex in
                    lightboxPresentation = ReaderGalleryLightboxPresentation(index: selectedIndex)
                }
            }

            AttachmentFlowLayout(
                horizontalSpacing: PlumeMetrics.space2,
                verticalSpacing: PlumeMetrics.space2
            ) {
                ForEach(detail.attachments) { att in
                    let key = "\(detail.summary.id):\(att.partId)"
                    let report = AttachmentSafetyAnalyzer.assess(
                        filename: att.filename,
                        contentType: att.contentType,
                        sizeBytes: att.sizeBytes
                    )
                    let helpText = resolvedHelpText(for: report)

                    AttachmentChipButton(
                        filename: report.sanitizedDisplayName,
                        sizeText: AttachmentSizeFormatter.format(bytes: att.sizeBytes, locale: store.effectiveLocale),
                        isDownloading: store.downloadingAttachmentKeys.contains(key),
                        safetyReport: report,
                        localeCode: store.effectiveLocaleCode,
                        helpText: helpText
                    ) {
                        if report.requiresConfirmation {
                            pendingRiskRequest = AttachmentRiskConfirmationRequest(report: report) {
                                Task {
                                    await store.downloadAndPreviewAttachment(
                                        messageId: detail.summary.id,
                                        partId: att.partId
                                    )
                                }
                            }
                        } else {
                            Task {
                                await store.downloadAndPreviewAttachment(
                                    messageId: detail.summary.id,
                                    partId: att.partId
                                )
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, PlumeMetrics.space6)
            .padding(.vertical, 2)
        }
        .attachmentRiskConfirmationAlert(
            request: $pendingRiskRequest,
            localeCode: store.effectiveLocaleCode
        )
        .sheet(item: $lightboxPresentation) { presentation in
            ReaderImageLightboxSheetView(
                detail: detail,
                items: imageItems,
                initialIndex: presentation.index,
                store: store
            )
        }
    }

    private func resolvedHelpText(for report: AttachmentSafetyReport) -> String {
        let baseHelp = store.l("detail.attachment_open_help")
        guard report.level != .safe else { return baseHelp }
        let locale = store.effectiveLocaleCode
        let summary = report.findings
            .map { $0.reason.localizedTitle(localeCode: locale) }
            .joined(separator: "; ")
        return AttachmentSafetyL10n.format(
            "attachment_safety.tooltip.with_risk",
            localeCode: locale,
            report.level.localizedTitle(localeCode: locale),
            summary,
            baseHelp
        )
    }
}

// MARK: - Private Atelier Controls

struct TriageToolbarMenuButton: View {
    let currentCategory: MailCategory
    let isClassifying: Bool
    let localeCode: String
    let helpText: String
    let sectionTitle: String
    let aiReclassifyTitle: String
    let onSelectCategory: (MailCategory) -> Void
    let onAiReclassify: () -> Void
    let createRuleForSenderTitle: String
    let onCreateRuleForSender: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovering: Bool = false

    private var isActive: Bool {
        currentCategory != .primary
    }

    private var activeTint: Color {
        switch currentCategory {
        case .promotions: palette.accentWarning
        case .newsletters: palette.accentAi
        case .updates: palette.accentPrimary
        case .primary: palette.accentPrimary
        }
    }

    private var foregroundColor: Color {
        if isActive {
            return activeTint
        }
        return isHovering ? palette.inkPrimary : palette.inkSecondary
    }

    private var backgroundFill: Color {
        if isActive {
            return activeTint.opacity(palette.isDark ? 0.20 : 0.13)
        }
        return isHovering ? palette.surfaceHover : .clear
    }

    var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        Menu {
            Section(sectionTitle) {
                ForEach(MailCategory.allCases) { category in
                    Button {
                        onSelectCategory(category)
                    } label: {
                        HStack {
                            Text(category.localizedTitle(localeCode: localeCode))
                            if category == currentCategory {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            }

            Divider()

            Button {
                onAiReclassify()
            } label: {
                Label(aiReclassifyTitle, systemImage: "sparkles")
            }
            .disabled(isClassifying)

            Divider()

            Button {
                onCreateRuleForSender()
            } label: {
                Label(createRuleForSenderTitle, systemImage: "slider.horizontal.3")
            }
        } label: {
            Group {
                if isClassifying {
                    ProgressView()
                        .controlSize(.mini)
                        .scaleEffect(0.75)
                } else {
                    Image(systemName: "tray.2")
                        .font(.system(size: 13, weight: isActive ? .semibold : .medium))
                        .foregroundStyle(foregroundColor)
                }
            }
            .frame(width: PlumeMetrics.iconButtonSize, height: PlumeMetrics.iconButtonSize)
            .background(shape.fill(backgroundFill))
            .contentShape(shape)
            .animation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion), value: isHovering)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .focusEffectDisabled()
        .fixedSize()
        .onHover { isHovering = $0 }
        .help(helpText)
        .accessibilityLabel(helpText)
    }
}

struct ExportToolbarMenuButton: View {
    let helpText: String
    let printTitle: String
    let printHelpText: String
    let pdfTitle: String
    let markdownTitle: String
    let markdownThreadTitle: String
    let emlTitle: String
    var redactShareTitle: String? = nil
    let showThreadOption: Bool
    let onPrint: () -> Void
    let onExportPDF: () -> Void
    let onExportMarkdown: () -> Void
    let onExportMarkdownThread: () -> Void
    let onExportEML: () -> Void
    var onRedactShare: (() -> Void)? = nil

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovering: Bool = false

    var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        Menu {
            Button(action: onPrint) {
                Label("\(printTitle)  ⌘P", systemImage: "printer")
            }
            .help(printHelpText)

            Divider()

            Button(action: onExportPDF) {
                Label(pdfTitle, systemImage: "doc.richtext")
            }

            Button(action: onExportMarkdown) {
                Label(markdownTitle, systemImage: "doc.text")
            }

            if showThreadOption {
                Button(action: onExportMarkdownThread) {
                    Label(markdownThreadTitle, systemImage: "text.document")
                }
            }

            Button(action: onExportEML) {
                Label(emlTitle, systemImage: "envelope.open")
            }

            if let redactShareTitle, let onRedactShare {
                Divider()

                Button(action: onRedactShare) {
                    Label(redactShareTitle, systemImage: "checkmark.shield")
                }
            }
        } label: {
            Image(systemName: "square.and.arrow.up")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(isHovering ? palette.inkPrimary : palette.inkSecondary)
                .frame(width: PlumeMetrics.iconButtonSize, height: PlumeMetrics.iconButtonSize)
                .background(shape.fill(isHovering ? palette.surfaceHover : .clear))
                .contentShape(shape)
                .animation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion), value: isHovering)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .focusEffectDisabled()
        .fixedSize()
        .onHover { isHovering = $0 }
        .help(helpText)
        .accessibilityLabel(helpText)
    }
}

struct PlumeSubtlePillButton: View {
    let title: String
    var systemImage: String? = nil
    var prominentTint: Color? = nil
    var horizontalPadding: CGFloat = 10
    var isLoading: Bool = false
    var isDisabled: Bool = false
    let action: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovering: Bool = false

    var body: some View {
        let effectivelyDisabled = isDisabled || isLoading
        Button(action: action) {
            HStack(spacing: 5) {
                if isLoading {
                    ProgressView()
                        .controlSize(.mini)
                        .scaleEffect(0.75)
                        .frame(width: 11, height: 11)
                } else if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: 11, weight: .semibold))
                }
                Text(title)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .lineLimit(1)
            }
            .foregroundStyle(foregroundColor)
            .padding(.horizontal, horizontalPadding)
            .padding(.vertical, 5)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(backgroundColor)
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .strokeBorder(borderColor, lineWidth: 1)
            )
            .contentShape(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm))
            .animation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion), value: isHovering)
        }
        .buttonStyle(PlumePressButtonStyle())
        .disabled(effectivelyDisabled)
        .opacity(effectivelyDisabled ? 0.55 : 1)
        .onHover { isHovering = $0 }
    }

    private var foregroundColor: Color {
        if prominentTint != nil {
            return palette.inkOnAccent
        }
        return isHovering ? palette.inkPrimary : palette.inkSecondary
    }

    private var backgroundColor: Color {
        if let prominentTint {
            return isHovering ? prominentTint.opacity(0.90) : prominentTint
        }
        return isHovering ? palette.surfaceHover : palette.surfaceSubtle
    }

    private var borderColor: Color {
        if prominentTint != nil {
            return .clear
        }
        return isHovering ? palette.borderStrong : palette.borderSubtle
    }
}

struct AttachmentChipButton: View {
    let filename: String
    let sizeText: String
    let isDownloading: Bool
    let safetyReport: AttachmentSafetyReport
    let localeCode: String
    let helpText: String
    let action: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered: Bool = false

    private var iconTint: Color {
        switch safetyReport.level {
        case .safe: palette.accentPrimary
        case .caution: palette.accentWarning
        case .highRisk: palette.accentDanger
        }
    }

    private var iconSoftBackground: Color {
        switch safetyReport.level {
        case .safe: palette.accentPrimarySoft
        case .caution: palette.accentWarningSoft
        case .highRisk: palette.accentDangerSoft
        }
    }

    private var fileIcon: String {
        let ext = (filename as NSString).pathExtension.lowercased()
        switch ext {
        case "pdf":
            return "doc.richtext.fill"
        case "png", "jpg", "jpeg", "gif", "webp", "heic", "svg":
            return "photo.fill"
        case "zip", "tar", "gz", "7z", "rar":
            return "doc.zipper"
        case "xls", "xlsx", "csv", "numbers":
            return "tablecells.fill"
        case "mp3", "wav", "m4a", "aac", "flac":
            return "waveform"
        case "mp4", "mov", "webm", "mkv":
            return "film.fill"
        case "swift", "rs", "ts", "js", "py", "json", "md", "html", "css":
            return "chevron.left.forwardslash.chevron.right"
        default:
            return "doc.fill"
        }
    }

    var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
        Button(action: action) {
            HStack(spacing: 8) {
                ZStack {
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .fill(iconSoftBackground)
                        .frame(width: 28, height: 28)

                    if isDownloading {
                        ProgressView()
                            .controlSize(.small)
                            .scaleEffect(0.72)
                    } else {
                        Image(systemName: fileIcon)
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(iconTint)
                    }
                }

                VStack(alignment: .leading, spacing: 1.5) {
                    HStack(spacing: 5) {
                        Text(filename)
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.medium)
                            .foregroundStyle(palette.inkPrimary)
                            .lineLimit(1)

                        if safetyReport.level != .safe {
                            AttachmentSafetyBadge(
                                level: safetyReport.level,
                                localeCode: localeCode
                            )
                        }
                    }
                    Text(sizeText)
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                }

                if !isDownloading {
                    Image(systemName: "arrow.down.circle")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(isHovered ? iconTint : palette.inkTertiary)
                        .padding(.leading, 2)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(
                shape.fill(isHovered && !isDownloading ? palette.surfaceCardElevated : palette.surfaceCard)
            )
            .overlay {
                if safetyReport.level == .highRisk {
                    shape.strokeBorder(
                        palette.accentDanger.opacity(isHovered ? 0.55 : 0.34),
                        lineWidth: 1
                    )
                } else if safetyReport.level == .caution {
                    shape.strokeBorder(
                        palette.accentWarning.opacity(isHovered ? 0.48 : 0.28),
                        lineWidth: 1
                    )
                } else if isHovered && !isDownloading {
                    shape.strokeBorder(palette.borderStrong, lineWidth: 1)
                } else if palette.isDark {
                    shape.strokeBorder(palette.specularRimGradient, lineWidth: 1)
                } else {
                    shape.strokeBorder(palette.borderSubtle, lineWidth: 1)
                }
            }
            .contentShape(shape)
            .animation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion), value: isHovered)
        }
        .buttonStyle(PlumePressButtonStyle())
        .disabled(isDownloading)
        .opacity(isDownloading ? 0.72 : 1)
        .onHover { isHovered = $0 }
        .help(helpText)
    }
}
