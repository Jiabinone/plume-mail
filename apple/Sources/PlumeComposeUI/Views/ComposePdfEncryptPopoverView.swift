import AppKit
import PlumeModels
import PlumeAppCore
import PlumeComposeKit
import SwiftUI

/// Compact capsule chip rendered inside `ComposeAttachmentBudgetBarView` when PDF attachments
/// are attached, surfacing encryption state & leak-guard status and opening the encryption popover.
struct ComposePdfEncryptChipButton: View {
    let pdfAttachments: [ComposeAttachment]
    let localeCode: String
    let compact: Bool
    let composeSubject: String
    let composeBody: String
    let isShowingDemoPreview: Bool
    let demoState: ComposePdfEncryptDemoState
    var demoWatermarkBytes: Data? = nil
    var onIsPdfEncrypted: ((UUID) -> Bool)? = nil
    var onLastPdfEncryptResult: ((UUID) -> PdfEncryptResult?)? = nil
    var onActivePdfPasswords: (() -> [(filename: String, password: String)])? = nil
    var onEncryptPdf: ((UUID, PdfEncryptionOptions) async -> (result: PdfEncryptResult?, errorMessage: String?))? = nil

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showPopover: Bool = false

    private func isEncrypted(id: UUID) -> Bool {
        if isShowingDemoPreview {
            return demoState.encryptedIds.contains(id) || (onIsPdfEncrypted?(id) ?? false)
        }
        return onIsPdfEncrypted?(id) ?? false
    }

    private func activePasswordPairs() -> [(filename: String, password: String)] {
        if isShowingDemoPreview {
            return pdfAttachments.compactMap { att in
                guard let pw = demoState.activePasswords[att.id], !pw.isEmpty else { return nil }
                return (filename: att.filename, password: pw)
            }
        }
        return onActivePdfPasswords?() ?? []
    }

    var body: some View {
        let lockedCount = pdfAttachments.filter { isEncrypted(id: $0.id) }.count
        let anyLocked = lockedCount > 0
        let allLocked = !pdfAttachments.isEmpty && lockedCount == pdfAttachments.count
        let leakMatches = PdfEncryptEngine.detectPasswordLeaks(
            subject: composeSubject,
            body: composeBody,
            activePasswords: activePasswordPairs()
        )
        let hasLeak = !leakMatches.isEmpty

        let fg: Color = hasLeak
            ? palette.accentDanger
            : (allLocked ? palette.accentSuccess : palette.accentPrimary)
        let bg: Color = hasLeak
            ? palette.accentDangerSoft
            : (allLocked ? palette.accentSuccessSoft : palette.accentPrimarySoft)
        let icon = hasLeak
            ? "exclamationmark.shield.fill"
            : (anyLocked ? "lock.shield.fill" : "lock.shield")
        let titleKey: String = {
            if hasLeak && !compact {
                return "pdf_encrypt.chip.leak_alert"
            }
            if compact {
                return "pdf_encrypt.chip.compact"
            }
            return anyLocked ? "pdf_encrypt.chip.locked" : "pdf_encrypt.chip.action"
        }()

        Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                showPopover.toggle()
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 10, weight: .semibold))
                Text(PdfEncryptL10n.string(titleKey, localeCode: localeCode))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .lineLimit(1)
            }
            .foregroundStyle(fg)
            .padding(.horizontal, 7.5)
            .padding(.vertical, 2.5)
            .background(Capsule().fill(bg))
            .overlay(Capsule().strokeBorder(fg.opacity(0.28), lineWidth: 0.75))
            .contentShape(Capsule())
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
        .focusEffectDisabled()
        .fixedSize()
        .help(PdfEncryptL10n.string("pdf_encrypt.chip.help", localeCode: localeCode))
        .popover(isPresented: $showPopover, arrowEdge: .bottom) {
            ComposePdfEncryptPopoverView(
                pdfAttachments: pdfAttachments,
                localeCode: localeCode,
                leakMatches: leakMatches,
                isEncrypted: { isEncrypted(id: $0) },
                lastResult: { attId in
                    if isShowingDemoPreview, let demoRes = demoState.lastResults[attId] {
                        return demoRes
                    }
                    return onLastPdfEncryptResult?(attId)
                },
                onEncryptPdf: { id, options in
                    if isShowingDemoPreview,
                       let att = pdfAttachments.first(where: { $0.id == id }),
                       att.id == ComposePdfEncryptDemoState.demoPdfId || att.path == nil {
                        switch demoState.encrypt(
                            attachment: att,
                            sourceOverride: demoWatermarkBytes,
                            options: options
                        ) {
                        case .success(let res):
                            return (res, nil)
                        case .failure(let err):
                            return (nil, err.localizedMessage(localeCode: localeCode))
                        }
                    }
                    if let onEncryptPdf {
                        return await onEncryptPdf(id, options)
                    }
                    return (nil, PdfEncryptL10n.string("pdf_encrypt.error.source_unavailable", localeCode: localeCode))
                }
            )
        }
    }
}

/// Atelier 360pt popover for PDF password encryption, print/copy permission locking,
/// cryptographic password generation, out-of-band clipboard copy, and leak warning display.
struct ComposePdfEncryptPopoverView: View {
    let pdfAttachments: [ComposeAttachment]
    let localeCode: String
    let leakMatches: [PdfPasswordLeakMatch]
    let isEncrypted: (UUID) -> Bool
    let lastResult: (UUID) -> PdfEncryptResult?
    let onEncryptPdf: (UUID, PdfEncryptionOptions) async -> (result: PdfEncryptResult?, errorMessage: String?)

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var selectedAttachmentId: UUID? = nil
    @State private var password: String = ""
    @State private var revealPassword: Bool = false
    @State private var allowPrinting: Bool = true
    @State private var allowCopying: Bool = false
    @State private var isProcessing: Bool = false
    @State private var didCopyPassword: Bool = false
    @State private var statusMessage: String? = nil
    @State private var statusIsError: Bool = false

    private var activeAttachment: ComposeAttachment? {
        if let selectedAttachmentId,
           let matched = pdfAttachments.first(where: { $0.id == selectedAttachmentId }) {
            return matched
        }
        return pdfAttachments.first
    }

    private var strength: PdfPasswordStrength {
        PdfEncryptEngine.evaluatePasswordStrength(password)
    }

    private var canEncrypt: Bool {
        !isProcessing
            && activeAttachment != nil
            && !password.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && password.count >= PdfEncryptionOptions.minimumPasswordLength
    }

    var body: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            headerSection

            if !leakMatches.isEmpty {
                leakWarningCard
            }

            if pdfAttachments.isEmpty {
                Text(PdfEncryptL10n.string("pdf_encrypt.popover.empty", localeCode: localeCode))
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkSecondary)
                    .padding(.vertical, PlumeMetrics.space2)
            } else {
                if pdfAttachments.count > 1 {
                    targetSelectorStrip
                }

                passwordCard
                permissionsAndOutOfBandCard

                if let att = activeAttachment,
                   let res = lastResult(att.id),
                   isEncrypted(att.id) {
                    verifiedResultCard(res)
                }

                footerSection
            }
        }
        .padding(PlumeMetrics.space4)
        .frame(width: 360)
        .background(palette.surfaceFloating)
        .onAppear {
            if selectedAttachmentId == nil {
                selectedAttachmentId = activeAttachment?.id
            }
        }
    }

    // MARK: - Header & Leak Banner

    private var headerSection: some View {
        let lockedCount = pdfAttachments.filter { isEncrypted($0.id) }.count
        let anyLocked = lockedCount > 0
        let hasLeak = !leakMatches.isEmpty

        return HStack(alignment: .center, spacing: PlumeMetrics.space2) {
            Image(systemName: hasLeak ? "exclamationmark.shield.fill" : "lock.shield.fill")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(
                    hasLeak
                        ? palette.accentDanger
                        : (anyLocked ? palette.accentSuccess : palette.accentPrimary)
                )
                .frame(width: 28, height: 28)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .fill(
                            hasLeak
                                ? palette.accentDangerSoft
                                : (anyLocked ? palette.accentSuccessSoft : palette.accentPrimarySoft)
                        )
                )

            VStack(alignment: .leading, spacing: 2) {
                Text(PdfEncryptL10n.string("pdf_encrypt.popover.title", localeCode: localeCode))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)

                Text(
                    anyLocked
                        ? PdfEncryptL10n.format(
                            "pdf_encrypt.popover.subtitle_locked",
                            localeCode: localeCode,
                            Int64(lockedCount),
                            Int64(pdfAttachments.count)
                        )
                        : PdfEncryptL10n.string("pdf_encrypt.popover.subtitle", localeCode: localeCode)
                )
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(anyLocked ? palette.accentSuccess : palette.inkSecondary)
                .lineLimit(1)
            }

            Spacer(minLength: 0)
        }
    }

    private var leakWarningCard: some View {
        let cardShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return HStack(alignment: .top, spacing: PlumeMetrics.space2) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.accentDanger)
                .padding(.top, 1)

            Text(Self.leakBannerText(matches: leakMatches, localeCode: localeCode))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.accentDanger)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(PlumeMetrics.space2 + 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardShape.fill(palette.accentDangerSoft))
        .overlay(cardShape.strokeBorder(palette.accentDanger.opacity(0.35), lineWidth: 1))
    }

    static func leakBannerText(matches: [PdfPasswordLeakMatch], localeCode: String) -> String {
        let anySubject = matches.contains { $0.inSubject }
        let anyBody = matches.contains { $0.inBody }
        let locKey: String
        if anySubject && anyBody {
            locKey = "pdf_encrypt.leak.location.subject_and_body"
        } else if anySubject {
            locKey = "pdf_encrypt.leak.location.subject"
        } else {
            locKey = "pdf_encrypt.leak.location.body"
        }
        let locText = PdfEncryptL10n.string(locKey, localeCode: localeCode)

        if matches.count == 1, let first = matches.first {
            return PdfEncryptL10n.format(
                "pdf_encrypt.leak.banner_single",
                localeCode: localeCode,
                first.attachmentFilename,
                locText
            )
        }
        return PdfEncryptL10n.format(
            "pdf_encrypt.leak.banner_multi",
            localeCode: localeCode,
            Int64(matches.count),
            locText
        )
    }

    // MARK: - Attachment Selector

    private var targetSelectorStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(pdfAttachments) { att in
                    let selected = activeAttachment?.id == att.id
                    let locked = isEncrypted(att.id)
                    let pillShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)

                    Button {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                            selectedAttachmentId = att.id
                            statusMessage = nil
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: locked ? "lock.shield.fill" : "doc.richtext")
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(
                                    locked
                                        ? palette.accentSuccess
                                        : (selected ? palette.accentPrimary : palette.inkSecondary)
                                )
                            Text(att.filename)
                                .plumeFont(PlumeTypography.timestamp)
                                .fontWeight(selected ? .semibold : .medium)
                                .foregroundStyle(palette.inkPrimary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .frame(maxWidth: 132, alignment: .leading)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(pillShape.fill(selected ? palette.accentPrimarySoft : palette.surfaceCard))
                        .overlay(
                            pillShape.strokeBorder(
                                selected ? palette.accentPrimary.opacity(0.42) : palette.borderSubtle,
                                lineWidth: 1
                            )
                        )
                    }
                    .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
                    .focusEffectDisabled()
                }
            }
        }
    }

    // MARK: - Password & Strength Card

    private var passwordCard: some View {
        let cardShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: 6) {
                Text(PdfEncryptL10n.string("pdf_encrypt.password.label", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkSecondary)

                Spacer(minLength: 4)

                generatorChipButton(
                    icon: "text.word.spacing",
                    title: PdfEncryptL10n.string("pdf_encrypt.generate.passphrase", localeCode: localeCode)
                ) {
                    applyGeneratedPassword(PdfEncryptEngine.generateStrongPassphrase())
                }

                generatorChipButton(
                    icon: "key.fill",
                    title: PdfEncryptL10n.string("pdf_encrypt.generate.token", localeCode: localeCode)
                ) {
                    applyGeneratedPassword(PdfEncryptEngine.generateRandomToken())
                }
            }

            HStack(spacing: 6) {
                Group {
                    if revealPassword {
                        TextField(
                            PdfEncryptL10n.string("pdf_encrypt.password.placeholder", localeCode: localeCode),
                            text: $password
                        )
                    } else {
                        SecureField(
                            PdfEncryptL10n.string("pdf_encrypt.password.placeholder", localeCode: localeCode),
                            text: $password
                        )
                    }
                }
                .textFieldStyle(.plain)
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkPrimary)

                Button {
                    revealPassword.toggle()
                } label: {
                    Image(systemName: revealPassword ? "eye.slash" : "eye")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(palette.inkSecondary)
                        .frame(width: 22, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(
                    PdfEncryptL10n.string(
                        revealPassword ? "pdf_encrypt.password.hide_help" : "pdf_encrypt.password.show_help",
                        localeCode: localeCode
                    )
                )
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(palette.surfaceCard)
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .strokeBorder(palette.borderSubtle, lineWidth: 1)
            )

            strengthMeterRow
        }
        .padding(PlumeMetrics.space3)
        .background(cardShape.fill(palette.surfaceSubtle))
        .overlay(cardShape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func generatorChipButton(
        icon: String,
        title: String,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                action()
            }
        } label: {
            HStack(spacing: 3.5) {
                Image(systemName: icon)
                    .font(.system(size: 9.5, weight: .semibold))
                Text(title)
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.medium)
            }
            .foregroundStyle(palette.accentPrimary)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(Capsule().fill(palette.accentPrimarySoft))
            .overlay(Capsule().strokeBorder(palette.accentPrimary.opacity(0.24), lineWidth: 0.75))
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
        .focusEffectDisabled()
    }

    private var strengthMeterRow: some View {
        let ratio = CGFloat(strength.score) / 100.0
        let barColor = strengthColor(strength.tier)

        return VStack(alignment: .leading, spacing: 4) {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(palette.surfaceCard)
                        .frame(height: 5)
                    if ratio > 0 {
                        Capsule()
                            .fill(barColor)
                            .frame(width: max(6, geo.size.width * ratio), height: 5)
                            .animation(reduceMotion ? nil : PlumeMotion.snappy, value: ratio)
                    }
                }
            }
            .frame(height: 5)

            HStack(spacing: 6) {
                Text(
                    "\(PdfEncryptL10n.string("pdf_encrypt.strength.label", localeCode: localeCode)): \(strength.localizedLabel(localeCode: localeCode))"
                )
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.medium)
                .foregroundStyle(password.isEmpty ? palette.inkTertiary : barColor)

                Spacer(minLength: 4)

                if !password.isEmpty && password.count < PdfEncryptionOptions.minimumPasswordLength {
                    Text(PdfEncryptL10n.string("pdf_encrypt.strength.min_hint", localeCode: localeCode))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.accentDanger)
                } else if !password.isEmpty {
                    Text("\(strength.score)/100")
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                }
            }
        }
    }

    private func strengthColor(_ tier: PdfPasswordStrength.Tier) -> Color {
        switch tier {
        case .weak: return palette.accentDanger
        case .fair: return palette.accentWarning
        case .good: return palette.accentPrimary
        case .strong: return palette.accentSuccess
        }
    }

    // MARK: - Permissions & Out-of-band Card

    private var permissionsAndOutOfBandCard: some View {
        let cardShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            Text(PdfEncryptL10n.string("pdf_encrypt.permissions.label", localeCode: localeCode))
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.medium)
                .foregroundStyle(palette.inkSecondary)

            Toggle(isOn: $allowPrinting) {
                Text(PdfEncryptL10n.string("pdf_encrypt.permissions.allow_printing", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkPrimary)
            }
            .toggleStyle(.checkbox)
            .controlSize(.small)

            Toggle(isOn: $allowCopying) {
                Text(PdfEncryptL10n.string("pdf_encrypt.permissions.allow_copying", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkPrimary)
            }
            .toggleStyle(.checkbox)
            .controlSize(.small)

            Text(PdfEncryptL10n.string("pdf_encrypt.permissions.owner_auto_note", localeCode: localeCode))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)
                .fixedSize(horizontal: false, vertical: true)

            Divider()
                .overlay(palette.borderSubtle)

            HStack(alignment: .center, spacing: PlumeMetrics.space2) {
                Image(systemName: "bubble.left.and.text.bubble.right")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(palette.accentPrimary)

                Text(PdfEncryptL10n.string("pdf_encrypt.oob.tip", localeCode: localeCode))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: 4)

                Button {
                    copyPasswordToClipboard()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: didCopyPassword ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 9.5, weight: .semibold))
                        Text(
                            PdfEncryptL10n.string(
                                didCopyPassword
                                    ? "pdf_encrypt.action.copied_password"
                                    : "pdf_encrypt.action.copy_password",
                                localeCode: localeCode
                            )
                        )
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .lineLimit(1)
                    }
                    .foregroundStyle(didCopyPassword ? palette.accentSuccess : palette.inkPrimary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(didCopyPassword ? palette.accentSuccessSoft : palette.surfaceCard)
                    )
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .strokeBorder(
                                didCopyPassword ? palette.accentSuccess.opacity(0.32) : palette.borderSubtle,
                                lineWidth: 0.75
                            )
                    )
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                .focusEffectDisabled()
                .fixedSize()
                .disabled(password.isEmpty)
                .opacity(password.isEmpty ? 0.45 : 1.0)
            }
        }
        .padding(PlumeMetrics.space3)
        .background(cardShape.fill(palette.surfaceSubtle))
        .overlay(cardShape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Verified Result Card

    private func verifiedResultCard(_ result: PdfEncryptResult) -> some View {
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

    private func permissionBadge(allowed: Bool, title: String) -> some View {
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

    // MARK: - Footer & Actions

    private var footerSection: some View {
        HStack(alignment: .center, spacing: PlumeMetrics.space2) {
            if let statusMessage {
                HStack(spacing: 4) {
                    Image(systemName: statusIsError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                        .font(.system(size: 10.5, weight: .semibold))
                    Text(statusMessage)
                        .plumeFont(PlumeTypography.caption)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                .foregroundStyle(statusIsError ? palette.accentDanger : palette.accentSuccess)
            }

            Spacer(minLength: 4)

            let alreadyLocked = activeAttachment.map { isEncrypted($0.id) } ?? false
            Button {
                Task {
                    await encryptSelectedAttachment()
                }
            } label: {
                HStack(spacing: 6) {
                    if isProcessing {
                        ProgressView()
                            .controlSize(.mini)
                            .scaleEffect(0.75)
                            .tint(palette.inkOnAccent)
                    } else {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 11, weight: .semibold))
                    }
                    Text(
                        isProcessing
                            ? PdfEncryptL10n.string("pdf_encrypt.action.encrypting", localeCode: localeCode)
                            : PdfEncryptL10n.string(
                                alreadyLocked ? "pdf_encrypt.action.reencrypt" : "pdf_encrypt.action.encrypt",
                                localeCode: localeCode
                            )
                    )
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                }
                .foregroundStyle(palette.inkOnAccent)
                .padding(.horizontal, 12)
                .padding(.vertical, 6.5)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                        .fill(palette.accentPrimary)
                )
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
            .disabled(!canEncrypt)
            .opacity(canEncrypt ? 1.0 : 0.48)
        }
    }

    private func applyGeneratedPassword(_ generated: String) {
        password = generated
        revealPassword = true
        didCopyPassword = false
        statusMessage = nil
        statusIsError = false
    }

    private func copyPasswordToClipboard() {
        guard !password.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(password, forType: .string)
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            didCopyPassword = true
            statusIsError = false
            statusMessage = PdfEncryptL10n.string("pdf_encrypt.feedback.copied", localeCode: localeCode)
        }
    }

    @MainActor
    private func encryptSelectedAttachment() async {
        guard let att = activeAttachment, canEncrypt else { return }
        isProcessing = true
        statusMessage = nil
        statusIsError = false
        defer { isProcessing = false }

        let options = PdfEncryptionOptions(
            userPassword: password,
            ownerPassword: "",
            allowPrinting: allowPrinting,
            allowCopying: allowCopying
        )
        let outcome = await onEncryptPdf(att.id, options)
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            if let result = outcome.result {
                statusIsError = false
                statusMessage = PdfEncryptL10n.format(
                    "pdf_encrypt.feedback.success",
                    localeCode: localeCode,
                    ComposeAttachment.formattedByteSize(result.encryptedBytes)
                )
            } else {
                statusIsError = true
                statusMessage = outcome.errorMessage
                    ?? PdfEncryptL10n.string("pdf_encrypt.error.write_failed", localeCode: localeCode)
            }
        }
    }
}
