import AppKit
import PlumeModels
import PlumeAppCore
import PlumeAttachmentsUI
import PlumeAttachmentsKit
import QuickLookUI
import SwiftUI

struct AttachmentsHubDetailView: View {
    @Bindable var store: AppStore
    @Environment(\.plumePalette) private var palette
    @Environment(\.openWindow) var openWindow
    @State private var pendingRiskRequest: AttachmentRiskConfirmationRequest?
    @State private var pdfPrivacyTarget: IndexedAttachmentItem?
    @State private var zipInspectorTarget: IndexedAttachmentItem?
    @State private var imageMetadataTarget: IndexedAttachmentItem?
    @State private var csvExplorerTarget: IndexedAttachmentItem?
    @State private var nestedEmlTarget: IndexedAttachmentItem?
    @State private var aiStudioTarget: AttachmentAiStudioLaunchTarget?
    @State var ocrBilingualTarget: IndexedAttachmentItem?
    @State var safetyAiReports: [String: AttachmentSafetyAiReport] = [:]
    @State var safetyAiLoadingIds: Set<String> = []
    @State var safetyAiErrors: [String: String] = [:]
    @State var safetyAiStudioTarget: AttachmentSafetyAiLaunchTarget?

    var body: some View {
        let presentation = store.attachmentEmptyPresentation(
            visibleAttachments: store.combinedVisibleAttachments()
        )

        Group {
            switch presentation {
            case .selected(let item):
                ScrollView {
                    VStack(alignment: .leading, spacing: PlumeMetrics.space4) {
                        attachmentStudioCard(item)
                        AttachmentExtractedContentCardView(item: item, store: store)
                        AttachmentAiStudioCardView(item: item, store: store) { tab, autoTrigger in
                            aiStudioTarget = AttachmentAiStudioLaunchTarget(item: item, initialTab: tab, autoTriggerOnOpen: autoTrigger)
                        }
                        sourceEmailCard(item)
                    }
                    .padding(PlumeMetrics.space5)
                }
                .background(palette.canvasDetail)
            case .chooseAttachment:
                AttachmentsHubEmptyState(
                    icon: "paperclip",
                    title: store.l("attachments.empty_detail.title"),
                    subtitle: store.l("attachments.empty_detail.subtitle")
                )
            case .noMatches:
                if let context = AttachmentFilterContext(presentation: presentation, store: store) {
                    AttachmentFilterContextView(context: context, localeCode: store.effectiveLocaleCode) {
                        store.removeAttachmentFilter($0)
                    }
                } else {
                    Color.clear.accessibilityHidden(true)
                }
            case .loading, .emptyCatalog:
                Color.clear.accessibilityHidden(true)
            }
        }
        .background(palette.canvasDetail)
        .sheet(item: $store.quickLookSession) { AttachmentQuickLookSheet(session: $0, store: store) }
        .sheet(item: $pdfPrivacyTarget) { PdfPrivacyInspectorSheetView(item: $0, store: store) }
        .sheet(item: $zipInspectorTarget) { ZipArchiveInspectorSheetView(item: $0, store: store) }
        .sheet(item: $imageMetadataTarget) { ImageMetadataInspectorSheetView(item: $0, store: store) }
        .sheet(item: $csvExplorerTarget) { CsvDataExplorerSheetView(item: $0, store: store) }
        .sheet(item: $nestedEmlTarget) { NestedEmlViewerSheetView(item: $0, store: store) }
        .sheet(item: $aiStudioTarget) { AttachmentAiStudioSheetView(target: $0, store: store) }
        .sheet(item: $safetyAiStudioTarget) { attachmentSafetyAiStudioSheet($0) }
        .sheet(item: $ocrBilingualTarget) { ocrBilingualStudioSheet($0) }
        .attachmentRiskConfirmationAlert(
            request: $pendingRiskRequest,
            localeCode: store.effectiveLocaleCode
        )
    }

    private func attachmentStudioCard(_ item: IndexedAttachmentItem) -> some View {
        let isBusy = store.busyAttachmentIds.contains(item.id)
        let tint = categoryTint(item.category)
        let softBg = categorySoftBackground(item.category)
        let account = store.accounts.first(where: { $0.id == item.accountId })
        let safetyReport = AttachmentSafetyAnalyzer.assess(
            filename: item.filename,
            contentType: item.contentType,
            sizeBytes: item.sizeBytes
        )
        let detailFacts = AttachmentDetailFacts(report: safetyReport, rawContentType: item.contentType)

        return PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusLg,
            padding: EdgeInsets(
                top: PlumeMetrics.space5,
                leading: PlumeMetrics.space5,
                bottom: PlumeMetrics.space5,
                trailing: PlumeMetrics.space5
            ),
            elevation: .card
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space4) {
                HStack(alignment: .center, spacing: PlumeMetrics.space3) {
                    ZStack {
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                            .fill(softBg)
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                            .strokeBorder(tint.opacity(palette.isDark ? 0.30 : 0.18), lineWidth: 1)
                        Image(systemName: item.iconSystemName)
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundStyle(tint)
                    }
                    .frame(width: 48, height: 48)

                    VStack(alignment: .leading, spacing: 5) {
                        Text(safetyReport.sanitizedDisplayName)
                            .plumeFont(PlumeTypography.cardTitle)
                            .foregroundStyle(palette.inkPrimary)
                            .textSelection(.enabled)
                            .lineLimit(2)

                        HStack(spacing: PlumeMetrics.space2) {
                            Text(item.category.localizedTitle(localeCode: store.effectiveLocaleCode))
                                .plumeFont(PlumeTypography.timestamp)
                                .fontWeight(.semibold)
                                .foregroundStyle(tint)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2.5)
                                .background(Capsule().fill(softBg))
                                .fixedSize(horizontal: true, vertical: false)

                            if let account {
                                HStack(spacing: 5) {
                                    Circle()
                                        .fill(account.color.swiftUIColor)
                                        .frame(width: 6.5, height: 6.5)
                                    Text(account.displayName)
                                        .plumeFont(PlumeTypography.timestamp)
                                        .fontWeight(.medium)
                                        .foregroundStyle(palette.inkSecondary)
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2.5)
                                .background(Capsule().fill(palette.surfaceSubtle))
                                .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1))
                                .fixedSize(horizontal: true, vertical: false)
                            }
                        }
                    }

                    Spacer(minLength: PlumeMetrics.space2)
                }

                // 类型可能跨行。保留完整 MIME 参数供查看，不影响安全判定。
                HStack(alignment: .top, spacing: PlumeMetrics.space3) {
                    metadataPill(label: store.l("attachments.stat.size")) {
                        Text(item.formattedSize(locale: store.effectiveLocale))
                            .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .lineLimit(1)
                    }
                    metadataPill(label: store.l("attachments.stat.type")) {
                        AttachmentDetailTypeValue(
                            displayType: detailFacts.displayType,
                            fullContentType: detailFacts.fullContentType ?? detailFacts.displayType
                        )
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.semibold)
                    }
                }

                AttachmentSafetyBannerView(
                    report: safetyReport,
                    localeCode: store.effectiveLocaleCode
                )
                attachmentSafetyAiDrawer(item: item, safetyReport: safetyReport)

                Rectangle()
                    .fill(palette.borderSubtle)
                    .frame(height: 1)

                // Wrapping Action Bar — zero clipping on narrow detail widths
                AttachmentFlowLayout(horizontalSpacing: PlumeMetrics.space2, verticalSpacing: PlumeMetrics.space2) {
                    Button {
                        if safetyReport.requiresConfirmation {
                            pendingRiskRequest = AttachmentRiskConfirmationRequest(report: safetyReport) {
                                Task { await store.quickLookAndIndexAttachment(item) }
                            }
                        } else {
                            Task { await store.quickLookAndIndexAttachment(item) }
                        }
                    } label: {
                        HStack(spacing: 6) {
                            if isBusy {
                                ProgressView()
                                    .controlSize(.small)
                                    .scaleEffect(0.75)
                                    .frame(width: 12, height: 12)
                                Text(store.l("attachments.action.preparing"))
                            } else {
                                Image(systemName: "eye")
                                    .font(.system(size: 11.5, weight: .semibold))
                                Text(store.l("attachments.action.quicklook"))
                            }
                        }
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkOnAccent)
                        .padding(.horizontal, PlumeMetrics.space3 + 2)
                        .padding(.vertical, 7)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                                .fill(palette.accentPrimary)
                        )
                    }
                    .buttonStyle(PlumePressButtonStyle())
                    .focusEffectDisabled()
                    .fixedSize(horizontal: true, vertical: false)
                    .disabled(isBusy)

                    Button {
                        Task { await store.saveAttachmentCopy(item) }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "square.and.arrow.down")
                                .font(.system(size: 11.5, weight: .semibold))
                            Text(store.l("attachments.action.save_copy"))
                        }
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.inkPrimary)
                        .padding(.horizontal, PlumeMetrics.space3)
                        .padding(.vertical, 7)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                                .fill(palette.surfaceSubtle)
                        )
                        .overlay(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                                .strokeBorder(palette.borderSubtle, lineWidth: 1)
                        )
                    }
                    .buttonStyle(PlumePressButtonStyle())
                    .focusEffectDisabled()
                    .fixedSize(horizontal: true, vertical: false)
                    .disabled(isBusy)

                    Button { aiStudioTarget = AttachmentAiStudioLaunchTarget(item: item, initialTab: .brief, autoTriggerOnOpen: false) } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "sparkles").font(.system(size: 11.5, weight: .semibold))
                            Text(AttachmentAiStudioL10n.string("att_ai.hub.button", localeCode: store.effectiveLocaleCode))
                        }
                        .plumeFont(PlumeTypography.callout).fontWeight(.medium).foregroundStyle(palette.accentAi)
                        .padding(.horizontal, PlumeMetrics.space3).padding(.vertical, 7)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).fill(palette.accentAiSoft))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.35 : 0.22), lineWidth: 1))
                    }
                    .buttonStyle(PlumePressButtonStyle()).focusEffectDisabled()
                    .fixedSize(horizontal: true, vertical: false).disabled(isBusy)
                    .help(AttachmentAiStudioL10n.string("att_ai.hub.button_help", localeCode: store.effectiveLocaleCode))

                    ocrBilingualTrigger(for: item)

                    if item.filename.lowercased().hasSuffix(".pdf") || item.contentType.lowercased().contains("pdf") {
                        Button { pdfPrivacyTarget = item } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "shield.lefthalf.filled").font(.system(size: 11.5, weight: .semibold))
                                Text(PdfPrivacyL10n.string("pdf_privacy.hub.button", localeCode: store.effectiveLocaleCode))
                            }
                            .plumeFont(PlumeTypography.callout).fontWeight(.medium).foregroundStyle(palette.accentPrimary)
                            .padding(.horizontal, PlumeMetrics.space3).padding(.vertical, 7)
                            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).fill(palette.accentPrimarySoft))
                            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).strokeBorder(palette.accentPrimary.opacity(palette.isDark ? 0.35 : 0.22), lineWidth: 1))
                        }
                        .buttonStyle(PlumePressButtonStyle()).focusEffectDisabled()
                        .fixedSize(horizontal: true, vertical: false).disabled(isBusy)
                        .help(PdfPrivacyL10n.string("pdf_privacy.hub.button_help", localeCode: store.effectiveLocaleCode))
                    }

                    if ZipArchiveInspectorEngine.isZipAttachment(filename: item.filename, contentType: item.contentType) {
                        Button { zipInspectorTarget = item } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "doc.zipper").font(.system(size: 11.5, weight: .semibold))
                                Text(ZipArchiveInspectorL10n.string("zip_inspector.hub.button", localeCode: store.effectiveLocaleCode))
                            }
                            .plumeFont(PlumeTypography.callout).fontWeight(.medium).foregroundStyle(palette.accentPrimary)
                            .padding(.horizontal, PlumeMetrics.space3).padding(.vertical, 7)
                            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).fill(palette.accentPrimarySoft))
                            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).strokeBorder(palette.accentPrimary.opacity(palette.isDark ? 0.35 : 0.22), lineWidth: 1))
                        }
                        .buttonStyle(PlumePressButtonStyle()).focusEffectDisabled()
                        .fixedSize(horizontal: true, vertical: false).disabled(isBusy)
                        .help(ZipArchiveInspectorL10n.string("zip_inspector.hub.button_help", localeCode: store.effectiveLocaleCode))
                    }

                    if ImageMetadataInspectorEngine.isImageAttachment(filename: item.filename, contentType: item.contentType) {
                        Button { imageMetadataTarget = item } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "camera.metering.center.weighted").font(.system(size: 11.5, weight: .semibold))
                                Text(ImageMetadataInspectorL10n.string("image_inspector.hub.button", localeCode: store.effectiveLocaleCode))
                            }
                            .plumeFont(PlumeTypography.callout).fontWeight(.medium).foregroundStyle(palette.accentPrimary)
                            .padding(.horizontal, PlumeMetrics.space3).padding(.vertical, 7)
                            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).fill(palette.accentPrimarySoft))
                            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).strokeBorder(palette.accentPrimary.opacity(palette.isDark ? 0.35 : 0.22), lineWidth: 1))
                        }
                        .buttonStyle(PlumePressButtonStyle()).focusEffectDisabled()
                        .fixedSize(horizontal: true, vertical: false).disabled(isBusy)
                        .help(ImageMetadataInspectorL10n.string("image_inspector.hub.button_help", localeCode: store.effectiveLocaleCode))
                    }

                    if CsvDataExplorerEngine.isCsvAttachment(filename: item.filename, contentType: item.contentType) {
                        Button { csvExplorerTarget = item } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "tablecells").font(.system(size: 11.5, weight: .semibold))
                                Text(CsvDataExplorerL10n.string("csv_explorer.hub.button", localeCode: store.effectiveLocaleCode))
                            }
                            .plumeFont(PlumeTypography.callout).fontWeight(.medium).foregroundStyle(palette.accentPrimary)
                            .padding(.horizontal, PlumeMetrics.space3).padding(.vertical, 7)
                            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).fill(palette.accentPrimarySoft))
                            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).strokeBorder(palette.accentPrimary.opacity(palette.isDark ? 0.35 : 0.22), lineWidth: 1))
                        }
                        .buttonStyle(PlumePressButtonStyle()).focusEffectDisabled()
                        .fixedSize(horizontal: true, vertical: false).disabled(isBusy)
                        .help(CsvDataExplorerL10n.string("csv_explorer.hub.button_help", localeCode: store.effectiveLocaleCode))
                    }

                    if NestedEmlViewerEngine.isNestedEmlAttachment(filename: item.filename, contentType: item.contentType) {
                        Button { nestedEmlTarget = item } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "envelope.open.fill").font(.system(size: 11.5, weight: .semibold))
                                Text(NestedEmlViewerL10n.string("nested_eml.hub.button", localeCode: store.effectiveLocaleCode))
                            }
                            .plumeFont(PlumeTypography.callout).fontWeight(.medium).foregroundStyle(palette.accentPrimary)
                            .padding(.horizontal, PlumeMetrics.space3).padding(.vertical, 7)
                            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).fill(palette.accentPrimarySoft))
                            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).strokeBorder(palette.accentPrimary.opacity(palette.isDark ? 0.35 : 0.22), lineWidth: 1))
                        }
                        .buttonStyle(PlumePressButtonStyle()).focusEffectDisabled()
                        .fixedSize(horizontal: true, vertical: false).disabled(isBusy)
                        .help(NestedEmlViewerL10n.string("nested_eml.hub.button_help", localeCode: store.effectiveLocaleCode))
                    }

                    Button {
                        Task { await store.revealAttachmentInFinder(item) }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "folder")
                                .font(.system(size: 11.5, weight: .medium))
                            Text(store.l("attachments.action.reveal_finder"))
                        }
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.inkPrimary)
                        .padding(.horizontal, PlumeMetrics.space3)
                        .padding(.vertical, 7)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                                .fill(palette.surfaceSubtle)
                        )
                        .overlay(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                                .strokeBorder(palette.borderSubtle, lineWidth: 1)
                        )
                    }
                    .buttonStyle(PlumePressButtonStyle())
                    .focusEffectDisabled()
                    .fixedSize(horizontal: true, vertical: false)
                    .disabled(isBusy)

                }
            }
        }
    }

    private func sourceEmailCard(_ item: IndexedAttachmentItem) -> some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(
                top: PlumeMetrics.space4,
                leading: PlumeMetrics.space4,
                bottom: PlumeMetrics.space4,
                trailing: PlumeMetrics.space4
            ),
            elevation: .card
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                HStack(spacing: PlumeMetrics.space2) {
                    Text(store.l("attachments.source_email.section"))
                        .plumeFont(PlumeTypography.sectionHeader)
                        .foregroundStyle(palette.inkTertiary)

                    Spacer()

                    Text(
                        item.messageDate.formatted(
                            Date.FormatStyle(date: .abbreviated, time: .shortened, locale: store.effectiveLocale)
                        )
                    )
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                }

                HStack(alignment: .center, spacing: PlumeMetrics.space3) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(item.subject.isEmpty ? store.l("common.no_subject") : item.subject)
                            .plumeFont(PlumeTypography.callout)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.inkPrimary)
                            .lineLimit(2)

                        HStack(spacing: 5) {
                            Text(item.displaySender)
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(.medium)
                                .foregroundStyle(palette.inkSecondary)
                                .lineLimit(1)
                            if !item.senderAddr.isEmpty && item.senderAddr != item.displaySender {
                                Text("<\(item.senderAddr)>")
                                    .plumeFont(PlumeTypography.timestamp)
                                    .foregroundStyle(palette.inkTertiary)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    Button {
                        Task { await store.openSourceMessage(for: item) }
                    } label: {
                        HStack(spacing: 4) {
                            Text(store.l("attachments.source_email.open"))
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(.semibold)
                            Image(systemName: "arrow.right")
                                .font(.system(size: 10, weight: .semibold))
                        }
                        .foregroundStyle(palette.accentPrimary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                                .fill(palette.accentPrimarySoft)
                        )
                    }
                    .buttonStyle(PlumePressButtonStyle())
                    .focusEffectDisabled()
                    .fixedSize(horizontal: true, vertical: false)
                }
            }
        }
    }

    private func metadataPill<Value: View>(
        label: String, @ViewBuilder value: () -> Value
    ) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
            value()
                .foregroundStyle(palette.inkPrimary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                .fill(palette.surfaceSubtle)
        )
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                .strokeBorder(palette.borderSubtle, lineWidth: 1)
        )
    }

    private func categoryTint(_ category: AttachmentCategory) -> Color {
        switch category {
        case .pdfInvoice: palette.accentDanger
        case .images: palette.accentOtp
        case .documents: palette.accentPrimary
        case .archives: palette.accentWarning
        case .all, .other: palette.inkSecondary
        }
    }

    private func categorySoftBackground(_ category: AttachmentCategory) -> Color {
        switch category {
        case .pdfInvoice: palette.accentDangerSoft
        case .images: palette.accentOtpSoft
        case .documents: palette.accentPrimarySoft
        case .archives: palette.accentWarningSoft
        case .all, .other: palette.surfaceSubtle
        }
    }
}

// MARK: - Native Embedded QuickLook Preview Sheet

/// Embeds Apple's `QLPreviewView` so QuickLook renders PDFs, images, text, Markdown,
/// Office documents, and archives reliably inside macOS SwiftUI `NavigationSplitView`.
private struct EmbeddedQLPreviewView: NSViewRepresentable {
    let url: URL

    func makeNSView(context: Context) -> QLPreviewView {
        let view = QLPreviewView(frame: .zero, style: .normal) ?? QLPreviewView()
        view.autostarts = true
        view.shouldCloseWithWindow = true
        view.previewItem = url as NSURL
        return view
    }

    func updateNSView(_ nsView: QLPreviewView, context: Context) {
        if (nsView.previewItem?.previewItemURL) != url {
            nsView.previewItem = url as NSURL
            nsView.refreshPreviewItem()
        }
    }

    static func dismantleNSView(_ nsView: QLPreviewView, coordinator: ()) {
        nsView.close()
    }
}

private struct AttachmentQuickLookSheet: View {
    let session: AttachmentQuickLookSession
    @Bindable var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.plumePalette) private var palette
    @State private var pendingRiskRequest: AttachmentRiskConfirmationRequest?
    @State private var pdfPrivacyTarget: IndexedAttachmentItem?
    @State private var zipInspectorTarget: IndexedAttachmentItem?
    @State private var imageMetadataTarget: IndexedAttachmentItem?
    @State private var csvExplorerTarget: IndexedAttachmentItem?
    @State private var nestedEmlTarget: IndexedAttachmentItem?

    private var safetyReport: AttachmentSafetyReport {
        AttachmentSafetyAnalyzer.assess(
            filename: session.item.filename,
            contentType: session.item.contentType,
            sizeBytes: session.item.sizeBytes
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: PlumeMetrics.space3) {
                ZStack {
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .fill(palette.accentPrimarySoft)
                    Image(systemName: session.item.category.systemImage)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(palette.accentPrimary)
                }
                .frame(width: 28, height: 28)

                VStack(alignment: .leading, spacing: 2) {
                    Text(safetyReport.sanitizedDisplayName)
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                    Text(
                        "\(session.item.category.localizedTitle(localeCode: store.effectiveLocaleCode)) · \(session.item.formattedSize(locale: store.effectiveLocale))"
                    )
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
                }

                Spacer(minLength: PlumeMetrics.space2)

                HStack(spacing: PlumeMetrics.space2) {
                    Button {
                        if safetyReport.requiresConfirmation {
                            pendingRiskRequest = AttachmentRiskConfirmationRequest(report: safetyReport) {
                                NSWorkspace.shared.open(session.fileURL)
                            }
                        } else {
                            NSWorkspace.shared.open(session.fileURL)
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "arrow.up.forward.app")
                                .font(.system(size: 11, weight: .medium))
                            Text(store.l("attachments.action.open_external"))
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(.medium)
                        }
                        .foregroundStyle(palette.inkPrimary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5.5)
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
                    .focusEffectDisabled()

                    Button {
                        NSWorkspace.shared.activateFileViewerSelecting([session.fileURL])
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "folder")
                                .font(.system(size: 11, weight: .medium))
                            Text(store.l("attachments.action.reveal_finder"))
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(.medium)
                        }
                        .foregroundStyle(palette.inkPrimary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5.5)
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
                    .focusEffectDisabled()

                    PlumeIconButton(
                        systemImage: "xmark",
                        size: 26,
                        iconSize: 11,
                        helpText: store.l("action.close"),
                        accessibilityLabelText: store.l("action.close")
                    ) {
                        store.quickLookSession = nil
                        dismiss()
                    }
                }
            }
            .padding(.horizontal, PlumeMetrics.space4)
            .padding(.vertical, PlumeMetrics.space3)
            .background(palette.canvasDetail)

            Rectangle()
                .fill(palette.borderSubtle)
                .frame(height: 1)

            EmbeddedQLPreviewView(url: session.fileURL)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipShape(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd))
                .overlay(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                        .strokeBorder(palette.borderSubtle, lineWidth: 1)
                )
                .plumeShadow(palette.shadowContact)
                .padding(PlumeMetrics.space4)
                .background(palette.canvasList)

            Rectangle()
                .fill(palette.borderSubtle)
                .frame(height: 1)

            HStack(spacing: PlumeMetrics.space3) {
                HStack(spacing: 6) {
                    Image(systemName: "envelope")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(palette.inkSecondary)
                    Text("\(session.item.displaySender) · \(session.item.subject)")
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)
                }

                Spacer(minLength: PlumeMetrics.space2)

                Button {
                    Task { await store.saveAttachmentCopy(session.item) }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "square.and.arrow.down")
                            .font(.system(size: 11, weight: .medium))
                        Text(store.l("attachments.action.save_copy"))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.medium)
                    }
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
                .focusEffectDisabled()

                Button {
                    let target = session.item
                    store.quickLookSession = nil
                    dismiss()
                    Task { await store.openSourceMessage(for: target) }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 10.5, weight: .semibold))
                        Text(store.l("attachments.action.open_source"))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.semibold)
                    }
                    .foregroundStyle(palette.inkOnAccent)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 5.5)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(palette.accentPrimary)
                    )
                }
                .buttonStyle(PlumePressButtonStyle())
                .focusEffectDisabled()
            }
            .padding(.horizontal, PlumeMetrics.space4)
            .padding(.vertical, PlumeMetrics.space3 - 2)
            .background(palette.canvasDetail)
        }
        .frame(width: 760, height: 600)
        .background(palette.canvasDetail)
        .onExitCommand {
            store.quickLookSession = nil
            dismiss()
        }
        .attachmentRiskConfirmationAlert(
            request: $pendingRiskRequest,
            localeCode: store.effectiveLocaleCode
        )
    }
}
