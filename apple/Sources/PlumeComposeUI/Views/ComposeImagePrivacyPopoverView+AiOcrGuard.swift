import PlumeAppCore
import PlumeClient
import PlumeComposeKit
import PlumeModels
import SwiftUI

extension ComposeImagePrivacyPopoverView {
    var isDemoActive: Bool {
        isShowingDemoPreview || (store?.isDemoMode ?? false) || CommandLine.arguments.contains("--demo")
    }

    private var activeOcrAttachment: ComposeAttachment? {
        if let selectedOcrAttachmentId,
           let match = imageAttachments.first(where: { $0.id == selectedOcrAttachmentId }) {
            return match
        }
        return imageAttachments.first
    }

    var ocrGuardDrawerSection: some View {
        let activeId = activeOcrAttachment?.id
        let activeScan = activeId.flatMap { ocrScanResults[$0] }
        let activeReport = activeId.flatMap { ocrAuditReports[$0] }
        return ComposeImageOcrAiDrawerView(
            localeCode: localeCode,
            imageCount: imageAttachments.count,
            scanResult: activeScan,
            auditReport: activeReport,
            isScanning: isOcrScanning,
            isAuditing: isOcrAiAuditing,
            onRunGuard: {
                Task {
                    guard let targetId = activeOcrAttachment?.id else { return }
                    await runAiPrivacyAudit(for: targetId)
                }
            },
            onOpenStudio: {
                if selectedOcrAttachmentId == nil {
                    selectedOcrAttachmentId = imageAttachments.first?.id
                }
                showOcrAiStudio = true
            }
        )
    }

    var ocrAiStudioSheet: some View {
        ComposeImageOcrAiStudioSheetView(
            store: store,
            imageAttachments: imageAttachments,
            composeSubject: composeSubject,
            composeBody: composeBody,
            localeCode: localeCode,
            isDemoActive: isDemoActive,
            scanResults: $ocrScanResults,
            auditReports: $ocrAuditReports,
            selectedAttachmentId: $selectedOcrAttachmentId,
            targetLanguage: $ocrTargetLanguage,
            isScanning: isOcrScanning,
            isAuditing: isOcrAiAuditing,
            isTranslating: isOcrTranslating,
            errorMessage: ocrErrorMessage,
            onRunAudit: { id in
                await runAiPrivacyAudit(for: id)
            },
            onTranslateLines: { id in
                await translateOcrLines(for: id)
            },
            onInsertCoverNote: onInsertCoverNote
        )
        .plumeThemeScope()
    }

    @MainActor
    func runInitialOcrScanIfNeeded() async {
        guard !imageAttachments.isEmpty else { return }
        if selectedOcrAttachmentId == nil {
            selectedOcrAttachmentId = imageAttachments.first?.id
        }
        guard ocrScanResults.isEmpty else { return }
        isOcrScanning = true
        defer { isOcrScanning = false }

        for att in imageAttachments {
            let bytes = resolveImageBytes(for: att)
            let scan = await ComposeImageOcrAiEngine.scanAttachment(
                att,
                imageData: bytes,
                localeCode: localeCode,
                isDemoMode: isDemoActive
            )
            ocrScanResults[att.id] = scan
        }
    }

    @MainActor
    func ensureScanResult(for attachmentId: UUID) async -> ComposeImageOcrScanResult? {
        if let existing = ocrScanResults[attachmentId] {
            return existing
        }
        guard let att = imageAttachments.first(where: { $0.id == attachmentId }) else {
            return nil
        }
        isOcrScanning = true
        defer { isOcrScanning = false }

        let bytes = resolveImageBytes(for: att)
        let scan = await ComposeImageOcrAiEngine.scanAttachment(
            att,
            imageData: bytes,
            localeCode: localeCode,
            isDemoMode: isDemoActive
        )
        ocrScanResults[attachmentId] = scan
        return scan
    }

    @MainActor
    func runAiPrivacyAudit(for attachmentId: UUID) async {
        ocrErrorMessage = nil
        guard let att = imageAttachments.first(where: { $0.id == attachmentId }) else { return }
        guard let scan = await ensureScanResult(for: attachmentId) else { return }

        let resolvedTarget = ocrTargetLanguage.resolvedTarget(
            detectedLanguages: scan.detectedLanguages,
            composeSubject: composeSubject,
            composeBody: composeBody,
            uiLocale: localeCode
        )

        let fallback = ComposeImageOcrAiEngine.makeFallbackAuditReport(
            attachmentId: attachmentId,
            filename: att.filename,
            ocrLines: scan.lines,
            findings: scan.localFindings,
            targetChoice: ocrTargetLanguage,
            resolvedTarget: resolvedTarget,
            localeCode: localeCode,
            isAiGenerated: false
        )

        let aiEnabled = store?.settings.ai.enabled ?? false
        let isLocalEndpoint = store?.settings.ai.isLocalEndpoint ?? false
        let cloudBlocked = (store?.composeTranslateLocalOnly ?? false) && aiEnabled && !isLocalEndpoint

        guard let store, aiEnabled, !cloudBlocked else {
            ocrAuditReports[attachmentId] = fallback
            return
        }

        isOcrAiAuditing = true
        defer { isOcrAiAuditing = false }

        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
        let glossaryParams = TranslationGlossaryStore.shared.rpcGlossaryParams
        let summary = inspectSummary(att)
        let prompt = ComposeImageOcrAiEngine.buildAuditPrompt(
            filename: att.filename,
            ocrLines: scan.lines,
            exifSummary: summary,
            composeSubject: composeSubject,
            composeBody: composeBody,
            targetLanguage: resolvedTarget,
            localeCode: localeCode
        )
        let uiLangCode = AppLanguage.from(code: localeCode) == .zhHans ? "zh-CN" : "en"

        do {
            let result = try await store.client.aiCompleteText(
                system: "Compose Image OCR Privacy & Bilingual Clearance Auditor",
                prompt: prompt,
                scenario: "analysis",
                outputLanguage: uiLangCode,
                responseFormat: "json",
                glossary: glossaryParams.isEmpty ? nil : glossaryParams
            )
            let parsed = ComposeImageOcrAiEngine.parseAuditResponse(
                result.text,
                attachmentId: attachmentId,
                filename: att.filename,
                ocrLines: scan.lines,
                fallbackFindings: scan.localFindings,
                targetChoice: ocrTargetLanguage,
                resolvedTarget: resolvedTarget,
                localeCode: localeCode
            )
            ocrAuditReports[attachmentId] = parsed
        } catch {
            ocrAuditReports[attachmentId] = fallback
            if !(isDemoActive && AiBriefingHelper.isNotConfiguredError(error.localizedDescription)) {
                ocrErrorMessage = ComposeImageOcrAiL10n.format(
                    "ocr_ai.error_fmt",
                    localeCode: localeCode,
                    error.localizedDescription
                )
            }
        }
    }

    @MainActor
    func translateOcrLines(for attachmentId: UUID) async {
        ocrErrorMessage = nil
        guard let scan = await ensureScanResult(for: attachmentId), !scan.lines.isEmpty else { return }

        let resolvedTarget = ocrTargetLanguage.resolvedTarget(
            detectedLanguages: scan.detectedLanguages,
            composeSubject: composeSubject,
            composeBody: composeBody,
            uiLocale: localeCode
        )

        let aiEnabled = store?.settings.ai.enabled ?? false
        let isLocalEndpoint = store?.settings.ai.isLocalEndpoint ?? false
        let cloudBlocked = (store?.composeTranslateLocalOnly ?? false) && aiEnabled && !isLocalEndpoint

        guard let store, aiEnabled, !cloudBlocked else {
            let translated = ComposeImageOcrAiEngine.applyFallbackTranslations(
                to: scan.lines,
                targetLanguage: resolvedTarget
            )
            ocrScanResults[attachmentId] = ComposeImageOcrScanResult(
                attachmentId: scan.attachmentId,
                filename: scan.filename,
                lines: translated,
                detectedLanguages: scan.detectedLanguages,
                localFindings: scan.localFindings,
                scannedAt: scan.scannedAt,
                isDemoFixture: scan.isDemoFixture
            )
            return
        }

        isOcrTranslating = true
        defer { isOcrTranslating = false }

        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
        let glossaryParams = TranslationGlossaryStore.shared.rpcGlossaryParams
        let payload = ComposeImageOcrAiEngine.buildOcrTranslationPayload(lines: scan.lines)

        do {
            let res = try await store.client.aiTranslateText(
                subject: "",
                body: payload,
                targetLanguage: resolvedTarget.aiLanguageCode,
                tone: "literal",
                glossary: glossaryParams.isEmpty ? nil : glossaryParams
            )
            let translated = ComposeImageOcrAiEngine.parseOcrTranslationResult(
                res.translatedBody,
                lines: scan.lines
            )
            ocrScanResults[attachmentId] = ComposeImageOcrScanResult(
                attachmentId: scan.attachmentId,
                filename: scan.filename,
                lines: translated,
                detectedLanguages: scan.detectedLanguages,
                localFindings: scan.localFindings,
                scannedAt: scan.scannedAt,
                isDemoFixture: scan.isDemoFixture
            )
        } catch {
            let fallbackLines = ComposeImageOcrAiEngine.applyFallbackTranslations(
                to: scan.lines,
                targetLanguage: resolvedTarget
            )
            ocrScanResults[attachmentId] = ComposeImageOcrScanResult(
                attachmentId: scan.attachmentId,
                filename: scan.filename,
                lines: fallbackLines,
                detectedLanguages: scan.detectedLanguages,
                localFindings: scan.localFindings,
                scannedAt: scan.scannedAt,
                isDemoFixture: scan.isDemoFixture
            )
            if !(isDemoActive && AiBriefingHelper.isNotConfiguredError(error.localizedDescription)) {
                ocrErrorMessage = ComposeImageOcrAiL10n.format(
                    "ocr_ai.error_fmt",
                    localeCode: localeCode,
                    error.localizedDescription
                )
            }
        }
    }

    private func resolveImageBytes(for attachment: ComposeAttachment) -> Data? {
        if let provided = loadSourceData?(attachment), !provided.isEmpty {
            return provided
        }
        if let path = attachment.path,
           !path.isEmpty,
           FileManager.default.isReadableFile(atPath: path),
           let diskData = try? Data(contentsOf: URL(fileURLWithPath: path)),
           !diskData.isEmpty {
            return diskData
        }
        return nil
    }
}
