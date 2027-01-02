import PlumeAppCore
import PlumeClient
import PlumeComposeKit
import PlumeModels
import SwiftUI

extension ComposePdfEncryptPopoverView {
    var isDemoActive: Bool {
        isShowingDemoPreview || (store?.isDemoMode ?? false) || CommandLine.arguments.contains("--demo")
    }

    var effectivePasswordForActiveAttachment: String {
        if !password.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return password
        }
        if let id = activeAttachment?.id,
           let stored = activePasswordLookup?(id),
           !stored.isEmpty {
            return stored
        }
        return ""
    }

    var activeAiReport: PdfEncryptAiHandoverReport? {
        guard let id = activeAttachment?.id else { return nil }
        return aiReports[id]
    }

    // MARK: - Verified Result Card (relocated from ComposePdfEncryptPopoverView to preserve line budget)

    func verifiedResultCard(_ result: PdfEncryptResult) -> some View {
        let cardShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        let origText = ComposeAttachment.formattedByteSize(result.originalBytes)
        let encText = ComposeAttachment.formattedByteSize(result.encryptedBytes)

        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "checkmark.shield.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(palette.accentSuccess)

                Text(PdfEncryptL10n.string("pdf_encrypt.result.verified", localeCode: localeCode))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.accentSuccess)

                Spacer(minLength: 4)

                Text("\(origText) → \(encText)")
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
            }

            HStack(spacing: 6) {
                permissionBadge(
                    allowed: result.allowPrinting,
                    title: PdfEncryptL10n.string(
                        result.allowPrinting ? "pdf_encrypt.result.print_allowed" : "pdf_encrypt.result.print_locked",
                        localeCode: localeCode
                    )
                )
                permissionBadge(
                    allowed: result.allowCopying,
                    title: PdfEncryptL10n.string(
                        result.allowCopying ? "pdf_encrypt.result.copy_allowed" : "pdf_encrypt.result.copy_locked",
                        localeCode: localeCode
                    )
                )
            }
        }
        .padding(PlumeMetrics.space2 + 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardShape.fill(palette.accentSuccessSoft.opacity(0.65)))
        .overlay(cardShape.strokeBorder(palette.accentSuccess.opacity(0.28), lineWidth: 1))
    }

    func permissionBadge(allowed: Bool, title: String) -> some View {
        let fg = allowed ? palette.inkSecondary : palette.accentPrimary
        let bg = allowed ? palette.surfaceCard : palette.accentPrimarySoft
        return HStack(spacing: 3) {
            Image(systemName: allowed ? "checkmark.circle" : "lock.fill")
                .font(.system(size: 8.5, weight: .semibold))
            Text(title)
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.medium)
        }
        .foregroundStyle(fg)
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(Capsule().fill(bg))
    }

    // MARK: - AI Handover Drawer & Studio Sheet

    var aiHandoverDrawerSection: some View {
        ComposePdfEncryptAiDrawerView(
            localeCode: localeCode,
            report: activeAiReport,
            targetLanguage: $aiTargetLanguage,
            isAuditing: isAiAuditing,
            canInsertIntoDraft: onInsertCoverNote != nil,
            onRunAudit: {
                Task {
                    guard let id = activeAttachment?.id else { return }
                    await runAiHandoverAudit(for: id)
                }
            },
            onOpenStudio: {
                if selectedAttachmentId == nil {
                    selectedAttachmentId = pdfAttachments.first?.id
                }
                showAiStudioSheet = true
            },
            onInsertCoverNote: onInsertCoverNote
        )
    }

    var aiHandoverStudioSheet: some View {
        ComposePdfEncryptAiStudioSheetView(
            store: store,
            pdfAttachments: pdfAttachments,
            composeSubject: composeSubject,
            composeBody: composeBody,
            recipientHint: recipientHint,
            leakMatches: leakMatches,
            activePasswords: allActivePasswordPairs(),
            activePasswordForSelected: effectivePasswordForActiveAttachment,
            localeCode: localeCode,
            isDemoActive: isDemoActive,
            selectedAttachmentId: $selectedAttachmentId,
            reports: $aiReports,
            targetLanguage: $aiTargetLanguage,
            register: $aiRegister,
            channel: $aiChannel,
            allowPrinting: $allowPrinting,
            allowCopying: $allowCopying,
            isAuditing: isAiAuditing,
            errorMessage: aiErrorMessage,
            onRunAudit: { id in
                await runAiHandoverAudit(for: id)
            },
            onApplyRecommendedPermissions: { recPrint, recCopy in
                allowPrinting = recPrint
                allowCopying = recCopy
                statusIsError = false
                statusMessage = ComposePdfEncryptAiL10n.string(
                    "pdf_ai.feedback.permissions_updated",
                    localeCode: localeCode
                )
            },
            onGeneratePassphrase: {
                applyGeneratedPassword(PdfEncryptEngine.generateStrongPassphrase())
            },
            onInsertCoverNote: onInsertCoverNote
        )
        .plumeThemeScope()
    }

    @MainActor
    func runAiHandoverAudit(for attachmentId: UUID) async {
        aiErrorMessage = nil
        guard let att = pdfAttachments.first(where: { $0.id == attachmentId }) else { return }

        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
        let glossaryEntries = TranslationGlossaryStore.shared.enabledEntries
        let glossaryParams = TranslationGlossaryStore.shared.rpcGlossaryParams
        let passwordPairs = allActivePasswordPairs()

        let fallback = ComposePdfEncryptAiEngine.makeFallbackReport(
            attachmentId: attachmentId,
            filename: att.filename,
            composeSubject: composeSubject,
            composeBody: composeBody,
            recipientHint: recipientHint,
            targetLanguage: aiTargetLanguage,
            register: aiRegister,
            channel: aiChannel,
            activePasswords: passwordPairs,
            glossaryEntries: glossaryEntries,
            localeCode: localeCode
        )

        let aiEnabled = store?.settings.ai.enabled ?? false
        let isLocalEndpoint = store?.settings.ai.isLocalEndpoint ?? false
        let cloudBlocked = (store?.composeTranslateLocalOnly ?? false) && aiEnabled && !isLocalEndpoint

        guard let store, aiEnabled, !cloudBlocked else {
            aiReports[attachmentId] = fallback
            return
        }

        isAiAuditing = true
        defer { isAiAuditing = false }

        // SECURITY: Never send plaintext PDF passwords in prompt; only pass count of draft leaks.
        let prompt = ComposePdfEncryptAiEngine.buildAuditPrompt(
            filename: att.filename,
            isEncrypted: isEncrypted(att.id),
            currentAllowPrinting: allowPrinting,
            currentAllowCopying: allowCopying,
            composeSubject: composeSubject,
            composeBody: composeBody,
            recipientHint: recipientHint,
            leakMatchCount: leakMatches.count,
            targetLanguage: aiTargetLanguage,
            register: aiRegister,
            channel: aiChannel,
            glossaryEntries: glossaryEntries,
            localeCode: localeCode
        )
        let uiLangCode = AppLanguage.from(code: localeCode) == .zhHans ? "zh-CN" : "en"

        do {
            let result = try await store.client.aiCompleteText(
                system: "Compose Encrypted PDF Bilingual Cover-Note & Zero-Leak Handover Studio",
                prompt: prompt,
                scenario: AiScenario.compose.rawValue,
                outputLanguage: uiLangCode,
                responseFormat: "json",
                glossary: glossaryParams.isEmpty ? nil : glossaryParams
            )
            let parsed = ComposePdfEncryptAiEngine.parseAuditResponse(
                result.text,
                attachmentId: attachmentId,
                filename: att.filename,
                composeSubject: composeSubject,
                composeBody: composeBody,
                recipientHint: recipientHint,
                targetLanguage: aiTargetLanguage,
                register: aiRegister,
                channel: aiChannel,
                activePasswords: passwordPairs,
                glossaryEntries: glossaryEntries,
                localeCode: localeCode
            )
            aiReports[attachmentId] = parsed
        } catch {
            aiReports[attachmentId] = fallback
            if !(isDemoActive && AiBriefingHelper.isNotConfiguredError(error.localizedDescription)) {
                aiErrorMessage = ComposePdfEncryptAiL10n.format(
                    "pdf_ai.error_fmt",
                    localeCode: localeCode,
                    error.localizedDescription
                )
            }
        }
    }

    private func allActivePasswordPairs() -> [(filename: String, password: String)] {
        var pairs = existingActivePasswordPairs
        let trimmed = password.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty, let att = activeAttachment {
            if !pairs.contains(where: { $0.filename == att.filename && $0.password == trimmed }) {
                pairs.append((filename: att.filename, password: trimmed))
            }
        }
        return pairs
    }
}
