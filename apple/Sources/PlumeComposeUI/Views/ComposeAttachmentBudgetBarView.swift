import PlumeModels
import PlumeAppCore
import PlumeComposeKit
import SwiftUI

package struct ComposeAttachmentBudgetBarView: View {
    package let attachments: [ComposeAttachment]
    package let localeCode: String
    package let isDemoMode: Bool
    package let onRemove: (UUID) -> Void
    package let onClearFailed: ([UUID]) -> Void
    package var onInspectImagePrivacy: ((ComposeAttachment) -> ImagePrivacyMetadataSummary?)? = nil
    package var onIsImageCleaned: ((UUID) -> Bool)? = nil
    package var onLastImageOptimizationResult: ((UUID) -> ImageOptimizationResult?)? = nil
    package var onOptimizeImage: ((UUID, ImagePrivacyOptions) async -> ImageOptimizationResult?)? = nil
    package var onOptimizeAllImages: ((ImagePrivacyOptions) async -> (processed: Int, savedBytes: Int))? = nil
    package var watermarkRecipientHint: String? = nil
    package var onIsAttachmentWatermarked: ((UUID) -> Bool)? = nil
    package var onLastWatermarkResult: ((UUID) -> WatermarkResult?)? = nil
    package var onLoadWatermarkSourceData: ((ComposeAttachment) -> Data?)? = nil
    package var onApplyWatermark: ((UUID, WatermarkOptions) async -> WatermarkResult?)? = nil
    package var composeSubject: String = ""
    package var composeBody: String = ""
    package var onIsPdfEncrypted: ((UUID) -> Bool)? = nil
    package var onLastPdfEncryptResult: ((UUID) -> PdfEncryptResult?)? = nil
    package var onActivePdfPasswords: (() -> [(filename: String, password: String)])? = nil
    package var onEncryptPdfAttachment: ((UUID, PdfEncryptionOptions) async -> (result: PdfEncryptResult?, errorMessage: String?))? = nil
    package var store: AppStore? = nil
    package var onInsertCoverNote: ((String) -> Void)? = nil

    @Environment(\.plumePalette) var palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    @State private var sortMode: ComposeAttachmentSortMode = .addedOrder
    @State private var dismissedDemoIds: Set<UUID> = []
    @State var demoImagePrivacy = ComposeImagePrivacyDemoState()
    @State var demoWatermark = ComposeWatermarkDemoState()
    @State var demoPdfEncrypt = ComposePdfEncryptDemoState()
    @State var showAiDrawer: Bool = false
    @State var showAiStudioSheet: Bool = false


    package init(
        attachments: [ComposeAttachment],
        localeCode: String,
        isDemoMode: Bool,
        onRemove: @escaping (UUID) -> Void,
        onClearFailed: @escaping ([UUID]) -> Void,
        onInspectImagePrivacy: ((ComposeAttachment) -> ImagePrivacyMetadataSummary?)? = nil,
        onIsImageCleaned: ((UUID) -> Bool)? = nil,
        onLastImageOptimizationResult: ((UUID) -> ImageOptimizationResult?)? = nil,
        onOptimizeImage: ((UUID, ImagePrivacyOptions) async -> ImageOptimizationResult?)? = nil,
        onOptimizeAllImages: ((ImagePrivacyOptions) async -> (processed: Int, savedBytes: Int))? = nil,
        watermarkRecipientHint: String? = nil,
        onIsAttachmentWatermarked: ((UUID) -> Bool)? = nil,
        onLastWatermarkResult: ((UUID) -> WatermarkResult?)? = nil,
        onLoadWatermarkSourceData: ((ComposeAttachment) -> Data?)? = nil,
        onApplyWatermark: ((UUID, WatermarkOptions) async -> WatermarkResult?)? = nil,
        composeSubject: String = "",
        composeBody: String = "",
        onIsPdfEncrypted: ((UUID) -> Bool)? = nil,
        onLastPdfEncryptResult: ((UUID) -> PdfEncryptResult?)? = nil,
        onActivePdfPasswords: (() -> [(filename: String, password: String)])? = nil,
        onEncryptPdfAttachment: ((UUID, PdfEncryptionOptions) async -> (result: PdfEncryptResult?, errorMessage: String?))? = nil,
        store: AppStore? = nil,
        onInsertCoverNote: ((String) -> Void)? = nil
    ) {
        self.attachments = attachments
        self.localeCode = localeCode
        self.isDemoMode = isDemoMode
        self.onRemove = onRemove
        self.onClearFailed = onClearFailed
        self.onInspectImagePrivacy = onInspectImagePrivacy
        self.onIsImageCleaned = onIsImageCleaned
        self.onLastImageOptimizationResult = onLastImageOptimizationResult
        self.onOptimizeImage = onOptimizeImage
        self.onOptimizeAllImages = onOptimizeAllImages
        self.watermarkRecipientHint = watermarkRecipientHint
        self.onIsAttachmentWatermarked = onIsAttachmentWatermarked
        self.onLastWatermarkResult = onLastWatermarkResult
        self.onLoadWatermarkSourceData = onLoadWatermarkSourceData
        self.onApplyWatermark = onApplyWatermark
        self.composeSubject = composeSubject
        self.composeBody = composeBody
        self.onIsPdfEncrypted = onIsPdfEncrypted
        self.onLastPdfEncryptResult = onLastPdfEncryptResult
        self.onActivePdfPasswords = onActivePdfPasswords
        self.onEncryptPdfAttachment = onEncryptPdfAttachment
        self.store = store
        self.onInsertCoverNote = onInsertCoverNote
    }
    package static func isDemoBudgetPreviewEnabled(
        isDemoMode: Bool,
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> Bool {
        isDemoMode && environment["PLUME_DEMO_ATTACHMENTS"] == "budget"
    }

    var isShowingDemoPreview: Bool {
        attachments.isEmpty && Self.isDemoBudgetPreviewEnabled(isDemoMode: isDemoMode)
    }

    var effectiveAttachments: [ComposeAttachment] {
        if !attachments.isEmpty {
            return attachments
        }
        guard Self.isDemoBudgetPreviewEnabled(isDemoMode: isDemoMode) else {
            return []
        }
        var list = ComposeAttachmentBudgetEngine
            .demoBudgetAttachments(localeCode: localeCode)
        if !dismissedDemoIds.contains(ComposeImagePrivacyDemoState.demoPhotoId) {
            list.append(demoImagePrivacy.attachment(localeCode: localeCode))
        }
        if !dismissedDemoIds.contains(ComposeWatermarkDemoState.demoPdfId) {
            var pdfAtt = demoWatermark.pdfAttachment(localeCode: localeCode)
            if demoPdfEncrypt.encryptedIds.contains(ComposePdfEncryptDemoState.demoPdfId),
               !demoPdfEncrypt.currentPdfBytes.isEmpty {
                pdfAtt.sizeBytes = demoPdfEncrypt.currentPdfBytes.count
            }
            list.append(pdfAtt)
        }
        return list.filter { !dismissedDemoIds.contains($0.id) }
    }

    private func resolvePasswordLeaks(activeList: [ComposeAttachment]) -> [PdfPasswordLeakMatch] {
        let activePasswords: [(filename: String, password: String)]
        if isShowingDemoPreview {
            activePasswords = activeList.compactMap { att in
                guard let pw = demoPdfEncrypt.activePasswords[att.id], !pw.isEmpty else {
                    return nil
                }
                return (filename: att.filename, password: pw)
            }
        } else {
            activePasswords = onActivePdfPasswords?() ?? []
        }
        return PdfEncryptEngine.detectPasswordLeaks(
            subject: composeSubject,
            body: composeBody,
            activePasswords: activePasswords
        )
    }

    package var body: some View {
        let activeList = effectiveAttachments
        if !activeList.isEmpty {
            let report = ComposeAttachmentBudgetEngine.analyze(activeList)
            let aiAuditReport = computeAiAuditReport(activeList: activeList, budgetReport: report)
            let displayed = ComposeAttachmentBudgetEngine.sorted(activeList, mode: sortMode)
            let leakMatches = resolvePasswordLeaks(activeList: activeList)
            let containerShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
            let borderColor = leakMatches.isEmpty
                ? headerBorderColor(for: report)
                : palette.accentDanger.opacity(palette.isDark ? 0.50 : 0.40)

            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                headerRow(report: report, aiAuditReport: aiAuditReport, attachmentCount: activeList.count, activeList: activeList)

                if !leakMatches.isEmpty {
                    passwordLeakBanner(matches: leakMatches)
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: PlumeMetrics.space2) {
                        ForEach(displayed) { att in
                            attachmentPill(att, risks: report.risksByAttachmentId[att.id] ?? [])
                        }
                    }
                    .padding(.vertical, 1)
                }

                if showAiDrawer {
                    aiAuditorDrawerSection(activeList: activeList, auditReport: aiAuditReport)
                }
            }
            .padding(.horizontal, PlumeMetrics.space3)
            .padding(.vertical, PlumeMetrics.space2)
            .background(containerShape.fill(palette.surfaceSubtle))
            .overlay(
                containerShape.strokeBorder(borderColor, lineWidth: 1)
            )
            .sheet(isPresented: $showAiStudioSheet) {
                aiAuditorStudioSheet(activeList: activeList, auditReport: aiAuditReport)
            }
        }
    }

    private func passwordLeakBanner(matches: [PdfPasswordLeakMatch]) -> some View {
        let bannerShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return HStack(alignment: .center, spacing: PlumeMetrics.space2) {
            Image(systemName: "exclamationmark.shield.fill")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(palette.accentDanger)

            Text(ComposePdfEncryptPopoverView.leakBannerText(matches: matches, localeCode: localeCode))
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.medium)
                .foregroundStyle(palette.accentDanger)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, PlumeMetrics.space2 + 2)
        .padding(.vertical, PlumeMetrics.space1 + 2)
        .background(bannerShape.fill(palette.accentDangerSoft))
        .overlay(
            bannerShape.strokeBorder(palette.accentDanger.opacity(0.32), lineWidth: 1)
        )
    }

    // MARK: - Header Budget Meter & Actions

    private func headerRow(
        report: ComposeAttachmentBudgetReport,
        aiAuditReport: ComposeAttachmentAiAuditReport,
        attachmentCount: Int,
        activeList: [ComposeAttachment]
    ) -> some View {
        ViewThatFits(in: .horizontal) {
            headerRowContent(
                report: report,
                aiAuditReport: aiAuditReport,
                attachmentCount: attachmentCount,
                activeList: activeList,
                compact: false
            )
            headerRowContent(
                report: report,
                aiAuditReport: aiAuditReport,
                attachmentCount: attachmentCount,
                activeList: activeList,
                compact: true
            )
        }
    }

    private func headerRowContent(
        report: ComposeAttachmentBudgetReport,
        aiAuditReport: ComposeAttachmentAiAuditReport,
        attachmentCount: Int,
        activeList: [ComposeAttachment],
        compact: Bool
    ) -> some View {
        let formattedUsed = ComposeAttachment.formattedByteSize(report.totalBytes)
        let formattedMax = ComposeAttachment.formattedByteSize(report.maxBytes)
        let usageText = ComposeAttachmentBudgetL10n.format(
            "compose.budget.usage",
            localeCode: localeCode,
            formattedUsed,
            formattedMax
        )
        let countText = attachmentCount == 1
            ? ComposeAttachmentBudgetL10n.string("compose.budget.count_single", localeCode: localeCode)
            : ComposeAttachmentBudgetL10n.format("compose.budget.count", localeCode: localeCode, Int64(attachmentCount))

        let imageAttachments = activeList.filter { ImagePrivacyHelper.isImageAttachment($0) && $0.error == nil }
        let watermarkableAttachments = activeList.filter { ComposeWatermarkHelper.isWatermarkSupported($0) && $0.error == nil }
        let pdfAttachments = activeList.filter { PdfEncryptEngine.isPdfAttachment($0) && $0.error == nil }

        return HStack(spacing: compact ? 6 : PlumeMetrics.space2) {
            HStack(spacing: compact ? 5 : 7) {
                budgetProgressBar(ratio: report.usageRatio, tier: report.tier, width: compact ? 44 : 56)

                Text(usageText)
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(report.tier == .healthy ? .medium : .semibold)
                    .foregroundStyle(tierForegroundColor(report.tier))
                    .lineLimit(1)
                    .fixedSize()

                if !compact {
                    Text("· \(countText)")
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                        .lineLimit(1)
                        .fixedSize()
                }
            }

            if let summary = riskSummaryBadge(report: report, attachments: activeList) {
                summary
            }

            if !imageAttachments.isEmpty {
                ComposeImagePrivacyChipButton(
                    imageAttachments: imageAttachments,
                    localeCode: localeCode,
                    compact: compact,
                    isShowingDemoPreview: isShowingDemoPreview,
                    demoState: demoImagePrivacy,
                    onInspectImagePrivacy: onInspectImagePrivacy,
                    onIsImageCleaned: onIsImageCleaned,
                    onLastImageOptimizationResult: onLastImageOptimizationResult,
                    onOptimizeImage: onOptimizeImage,
                    store: store,
                    composeSubject: composeSubject,
                    composeBody: composeBody,
                    loadSourceData: onLoadWatermarkSourceData,
                    onInsertCoverNote: onInsertCoverNote,
                    onOptimizeAllImages: onOptimizeAllImages
                )
            }

            if !watermarkableAttachments.isEmpty {
                ComposeWatermarkChipButton(
                    supportedAttachments: watermarkableAttachments,
                    localeCode: localeCode,
                    compact: compact,
                    isShowingDemoPreview: isShowingDemoPreview,
                    demoState: demoWatermark,
                    recipientHint: watermarkRecipientHint,
                    store: store,
                    composeSubject: composeSubject,
                    composeBody: composeBody,
                    onInsertCoverNote: onInsertCoverNote,
                    onIsWatermarked: onIsAttachmentWatermarked,
                    onLastResult: onLastWatermarkResult,
                    onLoadSourceData: onLoadWatermarkSourceData,
                    onApplyWatermark: onApplyWatermark
                )
            }

            if !pdfAttachments.isEmpty {
                ComposePdfEncryptChipButton(
                    pdfAttachments: pdfAttachments,
                    localeCode: localeCode,
                    compact: compact,
                    composeSubject: composeSubject,
                    composeBody: composeBody,
                    isShowingDemoPreview: isShowingDemoPreview,
                    demoState: demoPdfEncrypt,
                    demoWatermarkBytes: demoWatermark.appliedIds.contains(ComposeWatermarkDemoState.demoPdfId)
                        ? demoWatermark.currentPdfBytes
                        : nil,
                    store: store,
                    recipientHint: watermarkRecipientHint,
                    onInsertCoverNote: onInsertCoverNote,
                    onIsPdfEncrypted: onIsPdfEncrypted,
                    onLastPdfEncryptResult: onLastPdfEncryptResult,
                    onActivePdfPasswords: onActivePdfPasswords,
                    onEncryptPdf: onEncryptPdfAttachment
                )
            }

            aiAuditorHeaderChip(activeList: activeList, auditReport: aiAuditReport, compact: compact)

            if isShowingDemoPreview && !compact {
                Text(ComposeAttachmentBudgetL10n.string("compose.budget.demo_badge", localeCode: localeCode))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.accentPrimary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(palette.accentPrimarySoft))
                    .fixedSize()
            }

            Spacer(minLength: PlumeMetrics.space1)

            if report.uploadingCount > 0 {
                HStack(spacing: 4) {
                    ProgressView()
                        .controlSize(.mini)
                        .scaleEffect(0.7)
                        .frame(width: 11, height: 11)
                    Text(ComposeAttachmentBudgetL10n.format(
                        "compose.budget.uploading_count",
                        localeCode: localeCode,
                        Int64(report.uploadingCount)
                    ))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
                }
                .fixedSize()
            }

            if report.failedCount > 0 {
                clearFailedButton(activeList: activeList, failedCount: report.failedCount)
            }

            if attachmentCount >= 2 {
                sortToggleButton
            }
        }
    }

    private func budgetProgressBar(
        ratio: Double,
        tier: ComposeAttachmentBudgetTier,
        width barWidth: CGFloat = 56
    ) -> some View {
        let clamped = min(1.0, max(0.0, ratio))
        let fillWidth: CGFloat = clamped > 0 ? max(5, barWidth * CGFloat(clamped)) : 0
        let fillColor = tierBarColor(tier)

        return ZStack(alignment: .leading) {
            Capsule()
                .fill(palette.surfaceCard)
                .frame(width: barWidth, height: 6)

            if fillWidth > 0 {
                Capsule()
                    .fill(fillColor)
                    .frame(width: fillWidth, height: 6)
                    .animation(
                        reduceMotion ? nil : PlumeMotion.snappy,
                        value: fillWidth
                    )
            }
        }
        .overlay(
            Capsule()
                .strokeBorder(palette.borderSubtle, lineWidth: 0.75)
        )
        .help(tierTooltip(tier))
        .accessibilityLabel("\(tierTooltip(tier))")
    }

    private func riskSummaryBadge(
        report: ComposeAttachmentBudgetReport,
        attachments: [ComposeAttachment]
    ) -> AnyView? {
        let hasFileRisks = report.totalRiskyCount > 0
        let hasSizeWarning = report.tier == .exceeded || report.exceedsStrictProviderAdvisory
        guard hasFileRisks || hasSizeWarning else { return nil }

        let allRisks = Set(report.risksByAttachmentId.values.flatMap { $0 })
        let isHighSeverity = report.tier == .exceeded
            || allRisks.contains(.sensitiveCredential)
            || allRisks.contains(.executableOrScript)

        let labelText: String
        if hasFileRisks {
            labelText = report.totalRiskyCount == 1
                ? ComposeAttachmentBudgetL10n.string("compose.budget.risk.summary_single", localeCode: localeCode)
                : ComposeAttachmentBudgetL10n.format("compose.budget.risk.summary_plural", localeCode: localeCode, Int64(report.totalRiskyCount))
        } else if report.tier == .exceeded {
            labelText = ComposeAttachmentBudgetL10n.string("compose.budget.tier.exceeded", localeCode: localeCode)
        } else {
            labelText = ComposeAttachmentBudgetL10n.string("compose.budget.strict_provider", localeCode: localeCode)
        }

        let fg = isHighSeverity ? palette.accentDanger : palette.accentWarning
        let bg = isHighSeverity ? palette.accentDangerSoft : palette.accentWarningSoft
        let icon = hasFileRisks ? "exclamationmark.shield.fill" : "exclamationmark.triangle.fill"
        let tooltip = buildSummaryTooltip(report: report, attachments: attachments)

        return AnyView(
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 10, weight: .semibold))
                Text(labelText)
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .lineLimit(1)
            }
            .foregroundStyle(fg)
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(Capsule().fill(bg))
            .overlay(Capsule().strokeBorder(fg.opacity(0.28), lineWidth: 0.75))
            .fixedSize()
            .help(tooltip)
        )
    }

    private func clearFailedButton(activeList: [ComposeAttachment], failedCount: Int) -> some View {
        let pillShape = Capsule()
        let failedIds = activeList.filter { $0.error != nil }.map(\.id)
        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                if isShowingDemoPreview {
                    dismissedDemoIds.formUnion(failedIds)
                } else {
                    onClearFailed(failedIds)
                }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 10, weight: .semibold))
                Text(ComposeAttachmentBudgetL10n.format(
                    "compose.budget.clear_failed",
                    localeCode: localeCode,
                    Int64(failedCount)
                ))
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.medium)
                .lineLimit(1)
            }
            .foregroundStyle(palette.accentDanger)
            .padding(.horizontal, 7.5)
            .padding(.vertical, 2.5)
            .background(pillShape.fill(palette.accentDangerSoft))
            .overlay(pillShape.strokeBorder(palette.accentDanger.opacity(0.28), lineWidth: 0.75))
            .contentShape(pillShape)
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
        .focusEffectDisabled()
        .fixedSize()
        .help(ComposeAttachmentBudgetL10n.string("compose.budget.clear_failed_help", localeCode: localeCode))
    }

    private var sortToggleButton: some View {
        let isLargestFirst = sortMode == .largestFirst
        let pillShape = Capsule()
        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                sortMode = isLargestFirst ? .addedOrder : .largestFirst
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "arrow.up.arrow.down")
                    .font(.system(size: 9.5, weight: .semibold))
                Text(ComposeAttachmentBudgetL10n.string("compose.budget.sort.largest_first", localeCode: localeCode))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(isLargestFirst ? .semibold : .medium)
                    .lineLimit(1)
            }
            .foregroundStyle(isLargestFirst ? palette.accentPrimary : palette.inkSecondary)
            .padding(.horizontal, 7.5)
            .padding(.vertical, 2.5)
            .background(
                pillShape.fill(isLargestFirst ? palette.accentPrimarySoft : palette.surfaceCard)
            )
            .overlay(
                pillShape.strokeBorder(
                    isLargestFirst ? palette.accentPrimary.opacity(0.30) : palette.borderSubtle,
                    lineWidth: 0.75
                )
            )
            .contentShape(pillShape)
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
        .focusEffectDisabled()
        .fixedSize()
        .help(ComposeAttachmentBudgetL10n.string("compose.budget.sort.largest_first_help", localeCode: localeCode))
    }

    // MARK: - Enhanced Attachment Pill

    private func attachmentPill(_ att: ComposeAttachment, risks: [ComposeAttachmentRiskKind]) -> some View {
        let hasError = att.error != nil
        let hasHighRisk = risks.contains(.sensitiveCredential) || risks.contains(.executableOrScript)
        let hasAnyRisk = !risks.isEmpty
        let pillShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)

        let fillColor: Color
        let borderColor: Color
        if hasError {
            fillColor = palette.accentDangerSoft
            borderColor = palette.accentDanger.opacity(palette.isDark ? 0.45 : 0.34)
        } else if hasHighRisk {
            fillColor = palette.surfaceCard
            borderColor = palette.accentDanger.opacity(palette.isDark ? 0.48 : 0.36)
        } else if hasAnyRisk {
            fillColor = palette.surfaceCard
            borderColor = palette.accentWarning.opacity(palette.isDark ? 0.48 : 0.36)
        } else {
            fillColor = palette.surfaceCard
            borderColor = palette.borderSubtle
        }

        return HStack(spacing: 6) {
            if att.isUploading {
                ProgressView()
                    .controlSize(.mini)
                    .scaleEffect(0.72)
                    .frame(width: 12, height: 12)
            } else {
                Image(systemName: hasError ? "exclamationmark.triangle.fill" : att.sfSymbolName)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(
                        hasError
                            ? palette.accentDanger
                            : (hasHighRisk ? palette.accentDanger : (hasAnyRisk ? palette.accentWarning : palette.accentPrimary))
                    )
            }

            Text(att.filename)
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.medium)
                .foregroundStyle(hasError ? palette.accentDanger : palette.inkPrimary)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(maxWidth: 156, alignment: .leading)

            Text(att.formattedSize)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(hasError ? palette.accentDanger.opacity(0.85) : palette.inkTertiary)
                .fixedSize()

            if let primaryRisk = risks.first {
                riskPillBadge(primaryRisk, count: risks.count)
            }

            Button {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    if isShowingDemoPreview {
                        dismissedDemoIds.insert(att.id)
                    } else {
                        onRemove(att.id)
                    }
                }
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundStyle(hasError ? palette.accentDanger : palette.inkTertiary)
                    .frame(width: 15, height: 15)
                    .contentShape(Circle())
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.90))
            .help(L10n.format("compose.attach.remove_help", localeCode: localeCode, att.filename))
            .accessibilityLabel(L10n.format("compose.attach.remove_help", localeCode: localeCode, att.filename))
        }
        .padding(.leading, 8)
        .padding(.trailing, 5)
        .padding(.vertical, 5)
        .background(pillShape.fill(fillColor))
        .overlay(pillShape.strokeBorder(borderColor, lineWidth: 1))
        .help(pillTooltip(att, risks: risks))
    }

    private func riskPillBadge(_ kind: ComposeAttachmentRiskKind, count: Int) -> some View {
        let isHigh = kind == .sensitiveCredential || kind == .executableOrScript
        let fg = isHigh ? palette.accentDanger : palette.accentWarning
        let bg = isHigh ? palette.accentDangerSoft : palette.accentWarningSoft
        return HStack(spacing: 2) {
            Image(systemName: riskIconName(kind))
                .font(.system(size: 9, weight: .semibold))
            if count > 1 {
                Text("+\(count - 1)")
                    .font(.system(size: 9, weight: .semibold))
            }
        }
        .foregroundStyle(fg)
        .padding(.horizontal, 4.5)
        .padding(.vertical, 2)
        .background(Capsule().fill(bg))
        .fixedSize()
    }

    // MARK: - Helpers & Tooltips

    private func headerBorderColor(for report: ComposeAttachmentBudgetReport) -> Color {
        switch report.tier {
        case .healthy:
            return palette.borderSubtle
        case .warning:
            return palette.accentWarning.opacity(palette.isDark ? 0.34 : 0.28)
        case .exceeded:
            return palette.accentDanger.opacity(palette.isDark ? 0.42 : 0.34)
        }
    }

    private func tierBarColor(_ tier: ComposeAttachmentBudgetTier) -> Color {
        switch tier {
        case .healthy: return palette.accentSuccess
        case .warning: return palette.accentWarning
        case .exceeded: return palette.accentDanger
        }
    }

    private func tierForegroundColor(_ tier: ComposeAttachmentBudgetTier) -> Color {
        switch tier {
        case .healthy: return palette.inkSecondary
        case .warning: return palette.accentWarning
        case .exceeded: return palette.accentDanger
        }
    }

    private func tierTooltip(_ tier: ComposeAttachmentBudgetTier) -> String {
        switch tier {
        case .healthy:
            return ComposeAttachmentBudgetL10n.string("compose.budget.tier.healthy", localeCode: localeCode)
        case .warning:
            return ComposeAttachmentBudgetL10n.string("compose.budget.tier.warning", localeCode: localeCode)
        case .exceeded:
            return ComposeAttachmentBudgetL10n.string("compose.budget.tier.exceeded", localeCode: localeCode)
        }
    }

    private func riskIconName(_ kind: ComposeAttachmentRiskKind) -> String {
        switch kind {
        case .sensitiveCredential: return "key.fill"
        case .executableOrScript: return "terminal.fill"
        case .duplicateFilename: return "doc.on.doc.fill"
        }
    }

    private func riskTitle(_ kind: ComposeAttachmentRiskKind) -> String {
        switch kind {
        case .sensitiveCredential:
            return ComposeAttachmentBudgetL10n.string("compose.budget.risk.sensitive", localeCode: localeCode)
        case .executableOrScript:
            return ComposeAttachmentBudgetL10n.string("compose.budget.risk.executable", localeCode: localeCode)
        case .duplicateFilename:
            return ComposeAttachmentBudgetL10n.string("compose.budget.risk.duplicate", localeCode: localeCode)
        }
    }

    private func riskDetail(_ kind: ComposeAttachmentRiskKind) -> String {
        switch kind {
        case .sensitiveCredential:
            return ComposeAttachmentBudgetL10n.string("compose.budget.risk.sensitive_detail", localeCode: localeCode)
        case .executableOrScript:
            return ComposeAttachmentBudgetL10n.string("compose.budget.risk.executable_detail", localeCode: localeCode)
        case .duplicateFilename:
            return ComposeAttachmentBudgetL10n.string("compose.budget.risk.duplicate_detail", localeCode: localeCode)
        }
    }

    private func buildSummaryTooltip(
        report: ComposeAttachmentBudgetReport,
        attachments: [ComposeAttachment]
    ) -> String {
        var lines: [String] = []
        if report.tier == .exceeded {
            lines.append(ComposeAttachmentBudgetL10n.string("compose.budget.tier.exceeded", localeCode: localeCode))
        } else if report.exceedsStrictProviderAdvisory {
            lines.append(ComposeAttachmentBudgetL10n.string("compose.budget.strict_provider", localeCode: localeCode))
        }
        for att in attachments {
            guard let risks = report.risksByAttachmentId[att.id], !risks.isEmpty else { continue }
            let labels = risks.map { riskTitle($0) }.joined(separator: ", ")
            lines.append("• \(att.filename): \(labels)")
        }
        return lines.joined(separator: "\n")
    }

    private func pillTooltip(_ att: ComposeAttachment, risks: [ComposeAttachmentRiskKind]) -> String {
        var lines = ["\(att.filename) (\(att.formattedSize))"]
        if let err = att.error {
            lines.append(err)
        }
        for risk in risks {
            lines.append("\(riskTitle(risk)): \(riskDetail(risk))")
        }
        return lines.joined(separator: "\n")
    }
}
