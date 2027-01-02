import PlumeAppCore
import PlumeComposeKit
import PlumeModels
import SwiftUI

extension ComposeAttachmentBudgetBarView {
    func buildAiSecurityContext(activeList: [ComposeAttachment]) -> ComposeAttachmentAiSecurityContext {
        var cleanedImages: Set<UUID> = []
        var uncleanedImages: Set<UUID> = []
        var watermarked: Set<UUID> = []
        var unwatermarked: Set<UUID> = []
        var encryptedPdfs: Set<UUID> = []
        var unencryptedPdfs: Set<UUID> = []

        for att in activeList where att.error == nil {
            if ImagePrivacyHelper.isImageAttachment(att) {
                let isCleaned = (isShowingDemoPreview && att.id == ComposeImagePrivacyDemoState.demoPhotoId)
                    ? demoImagePrivacy.isCleaned
                    : (onIsImageCleaned?(att.id) ?? false)
                if isCleaned {
                    cleanedImages.insert(att.id)
                } else if isShowingDemoPreview || (onInspectImagePrivacy?(att)?.hasSensitiveMetadata == true) {
                    uncleanedImages.insert(att.id)
                }
            }

            if ComposeWatermarkHelper.isWatermarkSupported(att) {
                let isMarked = isShowingDemoPreview
                    ? demoWatermark.appliedIds.contains(att.id)
                    : (onIsAttachmentWatermarked?(att.id) ?? false)
                if isMarked {
                    watermarked.insert(att.id)
                } else {
                    unwatermarked.insert(att.id)
                }
            }

            if PdfEncryptEngine.isPdfAttachment(att) {
                let isLocked = isShowingDemoPreview
                    ? demoPdfEncrypt.encryptedIds.contains(att.id)
                    : (onIsPdfEncrypted?(att.id) ?? false)
                if isLocked {
                    encryptedPdfs.insert(att.id)
                } else {
                    unencryptedPdfs.insert(att.id)
                }
            }
        }

        return ComposeAttachmentAiSecurityContext(
            cleanedImageIds: cleanedImages,
            uncleanedImageIds: uncleanedImages,
            watermarkedIds: watermarked,
            unwatermarkedIds: unwatermarked,
            encryptedPdfIds: encryptedPdfs,
            unencryptedPdfIds: unencryptedPdfs
        )
    }

    func computeAiAuditReport(
        activeList: [ComposeAttachment],
        budgetReport: ComposeAttachmentBudgetReport
    ) -> ComposeAttachmentAiAuditReport {
        let context = buildAiSecurityContext(activeList: activeList)
        return ComposeAttachmentAiAuditorEngine.auditPackage(
            attachments: activeList,
            composeSubject: composeSubject,
            composeBody: composeBody,
            recipientHint: watermarkRecipientHint,
            budgetReport: budgetReport,
            securityContext: context,
            localeCode: localeCode,
            suggestedTargetLanguage: store?.composeState.suggestedTranslateLanguage
        )
    }

    func aiAuditorHeaderChip(
        activeList: [ComposeAttachment],
        auditReport: ComposeAttachmentAiAuditReport,
        compact: Bool
    ) -> some View {
        let pillShape = Capsule()
        let isActionRequired = auditReport.status == .actionRequired
        let isPolish = auditReport.status == .polishRecommended
        let fg: Color = isActionRequired
            ? palette.accentDanger
            : (isPolish ? palette.accentWarning : palette.accentAi)
        let bg: Color = isActionRequired
            ? palette.accentDangerSoft
            : (isPolish ? palette.accentWarningSoft : palette.accentAiSoft)

        let labelText: String
        if compact {
            labelText = ComposeAttachmentAiAuditorL10n.string("attach_ai.chip.compact", localeCode: localeCode)
        } else if !auditReport.findings.isEmpty {
            labelText = ComposeAttachmentAiAuditorL10n.format(
                "attach_ai.chip.warnings_fmt",
                localeCode: localeCode,
                Int64(auditReport.readinessScore),
                Int64(auditReport.findings.count)
            )
        } else {
            labelText = ComposeAttachmentAiAuditorL10n.format(
                "attach_ai.chip.score_fmt",
                localeCode: localeCode,
                Int64(auditReport.readinessScore)
            )
        }

        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                showAiDrawer.toggle()
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: showAiDrawer ? "sparkles" : "wand.and.sparkles")
                    .font(.system(size: 10, weight: .semibold))
                Text(labelText)
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .lineLimit(1)
            }
            .foregroundStyle(fg)
            .padding(.horizontal, 7.5)
            .padding(.vertical, 2.5)
            .background(pillShape.fill(bg))
            .overlay(
                pillShape.strokeBorder(
                    fg.opacity(showAiDrawer ? 0.55 : 0.28),
                    lineWidth: showAiDrawer ? 1 : 0.75
                )
            )
            .contentShape(pillShape)
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
        .focusEffectDisabled()
        .fixedSize()
        .help(ComposeAttachmentAiAuditorL10n.string("attach_ai.chip.help", localeCode: localeCode))
    }

    func aiAuditorDrawerSection(
        activeList: [ComposeAttachment],
        auditReport: ComposeAttachmentAiAuditReport
    ) -> some View {
        let context = buildAiSecurityContext(activeList: activeList)
        let targetLang = TranslationTargetLanguage.from(code: auditReport.recommendedTargetLanguage)
        return ComposeAttachmentAiDrawerView(
            auditReport: auditReport,
            attachments: activeList,
            localeCode: localeCode,
            canInsertCoverNote: onInsertCoverNote != nil,
            onInsertQuickManifest: {
                let quickResult = ComposeAttachmentAiAuditorEngine.buildFallbackResult(
                    attachments: activeList,
                    composeSubject: composeSubject,
                    composeBody: composeBody,
                    targetLanguage: targetLang,
                    tone: .executive,
                    glossaryCount: TranslationGlossaryStore.shared.enabledCount,
                    securityContext: context,
                    uiLocale: localeCode,
                    isDemoFallback: true
                )
                onInsertCoverNote?(quickResult.coverNoteTarget)
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    showAiDrawer = false
                }
            },
            onOpenStudio: {
                showAiStudioSheet = true
            },
            onDismiss: {
                showAiDrawer = false
            }
        )
    }

    func aiAuditorStudioSheet(
        activeList: [ComposeAttachment],
        auditReport: ComposeAttachmentAiAuditReport
    ) -> some View {
        let context = buildAiSecurityContext(activeList: activeList)
        return ComposeAttachmentAiStudioSheetView(
            store: store,
            attachments: activeList,
            composeSubject: composeSubject,
            composeBody: composeBody,
            auditReport: auditReport,
            securityContext: context,
            localeCode: localeCode,
            isDemoActive: isDemoMode || isShowingDemoPreview,
            onInsertCoverNote: onInsertCoverNote
        )
        .plumeThemeScope()
    }
}
