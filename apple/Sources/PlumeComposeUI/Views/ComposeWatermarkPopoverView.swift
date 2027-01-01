import CoreGraphics
import PlumeModels
import PlumeAppCore
import PlumeComposeKit
import SwiftUI

/// Observable in-memory 2-page PDF fixture used when `PLUME_DEMO_ATTACHMENTS=budget` is active
/// in `--demo` mode so PDF vector watermarking and live preview work immediately without disk I/O.
@Observable
@MainActor
final class ComposeWatermarkDemoState {
    static let demoPdfId = UUID(uuidString: "A1000000-0000-0000-0000-000000000007")!

    let originalPdfBytes: Data = ComposeWatermarkEngine.makeDemoConfidentialPDF()
    var currentPdfBytes: Data
    var filename: String = ""
    var appliedIds: Set<UUID> = []
    var lastResults: [UUID: WatermarkResult] = [:]

    init() {
        self.currentPdfBytes = ComposeWatermarkEngine.makeDemoConfidentialPDF()
    }

    func pdfAttachment(localeCode: String) -> ComposeAttachment {
        let resolvedName = filename.isEmpty
            ? ComposeWatermarkL10n.string("watermark.demo.pdf_filename", localeCode: localeCode)
            : filename
        return ComposeAttachment(
            id: Self.demoPdfId,
            uploadId: "demo-att-7",
            filename: resolvedName,
            contentType: "application/pdf",
            sizeBytes: currentPdfBytes.count
        )
    }

    func sourceBytes(for attachment: ComposeAttachment) -> Data? {
        if attachment.id == Self.demoPdfId {
            return originalPdfBytes
        }
        if ComposeWatermarkHelper.isImageAttachment(attachment) {
            return ComposeImagePrivacyEngine.makeDemoImageWithGPS()
        }
        return nil
    }

    func apply(
        to attachment: ComposeAttachment,
        options: WatermarkOptions,
        recipientHint: String?,
        localeCode: String
    ) -> WatermarkResult? {
        guard let source = sourceBytes(for: attachment) else { return nil }
        guard let res = ComposeWatermarkEngine.apply(
            data: source,
            filename: attachment.filename,
            contentType: attachment.contentType,
            options: options,
            recipientHint: recipientHint,
            date: Date(),
            localeCode: localeCode
        ) else {
            return nil
        }
        if attachment.id == Self.demoPdfId {
            currentPdfBytes = res.data
            filename = res.filename
        }
        appliedIds.insert(attachment.id)
        lastResults[attachment.id] = res
        return res
    }
}

/// Compact capsule button rendered in `ComposeAttachmentBudgetBarView` when PDF or image
/// attachments are present, opening `ComposeWatermarkPopoverView`.
struct ComposeWatermarkChipButton: View {
    let supportedAttachments: [ComposeAttachment]
    let localeCode: String
    let compact: Bool
    let isShowingDemoPreview: Bool
    let demoState: ComposeWatermarkDemoState
    var recipientHint: String? = nil
    var onIsWatermarked: ((UUID) -> Bool)? = nil
    var onLastResult: ((UUID) -> WatermarkResult?)? = nil
    var onLoadSourceData: ((ComposeAttachment) -> Data?)? = nil
    var onApplyWatermark: ((UUID, WatermarkOptions) async -> WatermarkResult?)? = nil

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showPopover: Bool = false

    private func isWatermarked(id: UUID) -> Bool {
        if isShowingDemoPreview {
            return demoState.appliedIds.contains(id) || (onIsWatermarked?(id) ?? false)
        }
        return onIsWatermarked?(id) ?? false
    }

    private func loadSourceData(for attachment: ComposeAttachment) -> Data? {
        if isShowingDemoPreview, let demoBytes = demoState.sourceBytes(for: attachment) {
            return demoBytes
        }
        if let provided = onLoadSourceData?(attachment) {
            return provided
        }
        if let path = attachment.path,
           !path.isEmpty,
           FileManager.default.isReadableFile(atPath: path) {
            return try? Data(contentsOf: URL(fileURLWithPath: path))
        }
        return nil
    }

    var body: some View {
        let appliedCount = supportedAttachments.filter { isWatermarked(id: $0.id) }.count
        let anyApplied = appliedCount > 0
        let fg: Color = anyApplied ? palette.accentSuccess : palette.accentPrimary
        let bg: Color = anyApplied ? palette.accentSuccessSoft : palette.accentPrimarySoft
        let icon = anyApplied ? "checkmark.seal.fill" : "seal"
        let titleKey = compact
            ? "watermark.chip.compact"
            : (anyApplied ? "watermark.chip.applied" : "watermark.chip.action")

        Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                showPopover.toggle()
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 10, weight: .semibold))
                Text(ComposeWatermarkL10n.string(titleKey, localeCode: localeCode))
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
        .help(ComposeWatermarkL10n.string("watermark.chip.help", localeCode: localeCode))
        .popover(isPresented: $showPopover, arrowEdge: .bottom) {
            ComposeWatermarkPopoverView(
                supportedAttachments: supportedAttachments,
                localeCode: localeCode,
                recipientHint: recipientHint ?? (isShowingDemoPreview ? "alice@fund.vc" : nil),
                isWatermarked: { isWatermarked(id: $0) },
                lastResult: { attId in
                    if isShowingDemoPreview, let demoRes = demoState.lastResults[attId] {
                        return demoRes
                    }
                    return onLastResult?(attId)
                },
                loadSourceData: { loadSourceData(for: $0) },
                onApplyWatermark: { id, options in
                    if isShowingDemoPreview,
                       let att = supportedAttachments.first(where: { $0.id == id }),
                       att.id == ComposeWatermarkDemoState.demoPdfId || att.path == nil {
                        return demoState.apply(
                            to: att,
                            options: options,
                            recipientHint: recipientHint ?? "alice@fund.vc",
                            localeCode: localeCode
                        )
                    }
                    return await onApplyWatermark?(id, options)
                }
            )
        }
    }
}

/// Atelier popover for configuring confidential vector PDF & raster image watermarks
/// with real-time thumbnail preview, recipient/date provenance macros, and one-click stamping.
struct ComposeWatermarkPopoverView: View {
    let supportedAttachments: [ComposeAttachment]
    let localeCode: String
    let recipientHint: String?
    let isWatermarked: (UUID) -> Bool
    let lastResult: (UUID) -> WatermarkResult?
    let loadSourceData: (ComposeAttachment) -> Data?
    let onApplyWatermark: (UUID, WatermarkOptions) async -> WatermarkResult?

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var selectedAttachmentId: UUID? = nil
    @State private var options = WatermarkOptions()
    @State private var isProcessing: Bool = false
    @State private var statusMessage: String? = nil
    @State private var statusIsError: Bool = false

    private var activeAttachment: ComposeAttachment? {
        if let selectedAttachmentId,
           let matched = supportedAttachments.first(where: { $0.id == selectedAttachmentId }) {
            return matched
        }
        return supportedAttachments.first(where: { ComposeWatermarkHelper.isPDFAttachment($0) })
            ?? supportedAttachments.first
    }

    private var resolvedWatermarkText: String {
        ComposeWatermarkHelper.resolveText(
            options: options,
            recipientHint: recipientHint,
            date: Date(),
            localeCode: localeCode
        )
    }

    private var appliedCount: Int {
        supportedAttachments.filter { isWatermarked($0.id) }.count
    }

    private var previewCGImage: CGImage? {
        guard let att = activeAttachment,
              let sourceData = loadSourceData(att) else {
            return nil
        }
        return ComposeWatermarkEngine.renderPreviewImage(
            sourceData: sourceData,
            isPDF: ComposeWatermarkHelper.isPDFAttachment(att),
            options: options,
            recipientHint: recipientHint,
            date: Date(),
            localeCode: localeCode,
            maxEdge: 360
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            headerSection

            if supportedAttachments.isEmpty {
                emptyStateView
            } else {
                if supportedAttachments.count > 1 {
                    targetSelectorStrip
                }
                previewCard
                controlsCard
                footerSection
            }
        }
        .padding(PlumeMetrics.space4)
        .frame(width: 368)
        .background(palette.surfaceFloating)
        .onAppear {
            if selectedAttachmentId == nil {
                selectedAttachmentId = activeAttachment?.id
            }
        }
    }

    // MARK: - Header

    private var headerSection: some View {
        HStack(alignment: .center, spacing: PlumeMetrics.space2) {
            Image(systemName: appliedCount > 0 ? "checkmark.seal.fill" : "seal.fill")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(appliedCount > 0 ? palette.accentSuccess : palette.accentPrimary)
                .frame(width: 28, height: 28)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .fill(appliedCount > 0 ? palette.accentSuccessSoft : palette.accentPrimarySoft)
                )

            VStack(alignment: .leading, spacing: 2) {
                Text(ComposeWatermarkL10n.string("watermark.popover.title", localeCode: localeCode))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)

                Text(subtitleText)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(appliedCount > 0 ? palette.accentSuccess : palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 0)
        }
    }

    private var subtitleText: String {
        if appliedCount > 0 {
            return ComposeWatermarkL10n.format(
                "watermark.popover.subtitle_applied",
                localeCode: localeCode,
                Int64(appliedCount)
            )
        }
        return ComposeWatermarkL10n.string("watermark.popover.subtitle", localeCode: localeCode)
    }

    private var emptyStateView: some View {
        Text(ComposeWatermarkL10n.string("watermark.popover.empty", localeCode: localeCode))
            .plumeFont(PlumeTypography.callout)
            .foregroundStyle(palette.inkSecondary)
            .padding(.vertical, PlumeMetrics.space3)
    }

    // MARK: - Attachment Selector

    private var targetSelectorStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(supportedAttachments) { att in
                    let isSelected = activeAttachment?.id == att.id
                    let stamped = isWatermarked(att.id)
                    let isPDF = ComposeWatermarkHelper.isPDFAttachment(att)
                    let pillShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)

                    Button {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                            selectedAttachmentId = att.id
                            statusMessage = nil
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: stamped ? "checkmark.seal.fill" : (isPDF ? "doc.richtext" : "photo"))
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(
                                    stamped
                                        ? palette.accentSuccess
                                        : (isSelected ? palette.accentPrimary : palette.inkSecondary)
                                )
                            Text(att.filename)
                                .plumeFont(PlumeTypography.timestamp)
                                .fontWeight(isSelected ? .semibold : .medium)
                                .foregroundStyle(palette.inkPrimary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .frame(maxWidth: 132, alignment: .leading)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(
                            pillShape.fill(isSelected ? palette.accentPrimarySoft : palette.surfaceCard)
                        )
                        .overlay(
                            pillShape.strokeBorder(
                                isSelected ? palette.accentPrimary.opacity(0.42) : palette.borderSubtle,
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

    // MARK: - Live Preview

    private var previewCard: some View {
        let cardShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        let att = activeAttachment
        let stamped = att.map { isWatermarked($0.id) } ?? false
        let res = att.flatMap { lastResult($0.id) }

        return VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: 6) {
                Text(ComposeWatermarkL10n.string("watermark.preview.label", localeCode: localeCode))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkSecondary)

                Spacer(minLength: 4)

                if let att {
                    let isPDF = ComposeWatermarkHelper.isPDFAttachment(att)
                    Text(ComposeWatermarkL10n.string(
                        isPDF ? "watermark.target.pdf_badge" : "watermark.target.image_badge",
                        localeCode: localeCode
                    ))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.accentPrimary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1.5)
                    .background(Capsule().fill(palette.accentPrimarySoft))

                    if stamped {
                        HStack(spacing: 3) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 9, weight: .semibold))
                            Text(badgeSummaryText(result: res))
                                .plumeFont(PlumeTypography.timestamp)
                                .fontWeight(.semibold)
                        }
                        .foregroundStyle(palette.accentSuccess)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1.5)
                        .background(Capsule().fill(palette.accentSuccessSoft))
                    }
                }
            }

            ZStack {
                RoundedRectangle(cornerRadius: PlumeMetrics.radiusSm, style: .continuous)
                    .fill(palette.surfaceCard)

                if let cgImage = previewCGImage {
                    Image(decorative: cgImage, scale: 1.0)
                        .resizable()
                        .interpolation(.high)
                        .aspectRatio(contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: PlumeMetrics.radiusSm - 2, style: .continuous))
                        .padding(6)
                } else {
                    VStack(spacing: 6) {
                        Image(systemName: "doc.text.magnifyingglass")
                            .font(.system(size: 18, weight: .medium))
                            .foregroundStyle(palette.inkTertiary)
                        Text(ComposeWatermarkL10n.string("watermark.preview.unavailable", localeCode: localeCode))
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkTertiary)
                            .multilineTextAlignment(.center)
                    }
                    .padding(PlumeMetrics.space3)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 156)
            .overlay(
                RoundedRectangle(cornerRadius: PlumeMetrics.radiusSm, style: .continuous)
                    .strokeBorder(palette.borderSubtle, lineWidth: 1)
            )

            Text(ComposeWatermarkL10n.format("watermark.preview.text_prefix", localeCode: localeCode, resolvedWatermarkText))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .padding(PlumeMetrics.space2 + 2)
        .background(cardShape.fill(palette.surfaceSubtle))
        .overlay(cardShape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func badgeSummaryText(result: WatermarkResult?) -> String {
        guard let result else {
            return ComposeWatermarkL10n.string("watermark.target.applied_badge", localeCode: localeCode)
        }
        let sizeText = ComposeAttachment.formattedByteSize(result.byteSize)
        if result.pageCount > 1 {
            return "\(result.pageCount)p · \(sizeText)"
        }
        return sizeText
    }

    // MARK: - Controls

    private var controlsCard: some View {
        let cardShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 1) {
            VStack(alignment: .leading, spacing: 6) {
                Text(ComposeWatermarkL10n.string("watermark.preset.label", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkSecondary)

                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 84), spacing: 6)],
                    alignment: .leading,
                    spacing: 6
                ) {
                    ForEach(WatermarkPreset.allCases) { preset in
                        let selected = options.preset == preset
                        Button {
                            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                                options.preset = preset
                            }
                        } label: {
                            Text(preset.localizedLabel(localeCode: localeCode))
                                .plumeFont(PlumeTypography.timestamp)
                                .fontWeight(selected ? .semibold : .medium)
                                .foregroundStyle(selected ? palette.accentPrimary : palette.inkSecondary)
                                .frame(maxWidth: .infinity)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 4.5)
                                .background(
                                    Capsule().fill(selected ? palette.accentPrimarySoft : palette.surfaceCard)
                                )
                                .overlay(
                                    Capsule().strokeBorder(
                                        selected ? palette.accentPrimary.opacity(0.38) : palette.borderSubtle,
                                        lineWidth: 0.75
                                    )
                                )
                        }
                        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                        .focusEffectDisabled()
                    }
                }
            }

            if options.preset == .custom {
                TextField(
                    ComposeWatermarkL10n.string("watermark.custom.placeholder", localeCode: localeCode),
                    text: $options.customText
                )
                .textFieldStyle(.roundedBorder)
                .controlSize(.small)
            }

            HStack(spacing: PlumeMetrics.space3) {
                Toggle(isOn: $options.includeRecipient) {
                    Text(recipientToggleLabel)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                .toggleStyle(.checkbox)
                .controlSize(.small)

                Spacer(minLength: 4)

                Toggle(isOn: $options.includeDate) {
                    Text(ComposeWatermarkL10n.string("watermark.toggle.date", localeCode: localeCode))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                }
                .toggleStyle(.checkbox)
                .controlSize(.small)
            }

            Divider()
                .overlay(palette.borderSubtle)

            VStack(alignment: .leading, spacing: 6) {
                Text(ComposeWatermarkL10n.string("watermark.placement.label", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkSecondary)

                Picker("", selection: $options.placement) {
                    ForEach(WatermarkPlacement.allCases) { placement in
                        Text(placement.localizedLabel(localeCode: localeCode)).tag(placement)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }

            HStack(spacing: PlumeMetrics.space2) {
                Text(ComposeWatermarkL10n.string("watermark.tint.label", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .frame(width: 44, alignment: .leading)

                HStack(spacing: 8) {
                    ForEach(WatermarkTint.allCases) { tint in
                        let selected = options.tint == tint
                        let rgb = tint.rgbComponents
                        let swatchColor = Color(red: rgb.red, green: rgb.green, blue: rgb.blue)
                        Button {
                            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                                options.tint = tint
                            }
                        } label: {
                            ZStack {
                                Circle()
                                    .fill(swatchColor)
                                    .frame(width: 18, height: 18)
                                if selected {
                                    Circle()
                                        .strokeBorder(Color.white, lineWidth: 1.5)
                                        .frame(width: 15, height: 15)
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 8.5, weight: .bold))
                                        .foregroundStyle(Color.white)
                                }
                            }
                            .overlay(
                                Circle()
                                    .strokeBorder(selected ? palette.inkPrimary : palette.borderSubtle, lineWidth: selected ? 1.5 : 0.75)
                            )
                        }
                        .buttonStyle(.plain)
                        .help(tint.localizedLabel(localeCode: localeCode))
                        .accessibilityLabel(tint.localizedLabel(localeCode: localeCode))
                    }
                }

                Spacer(minLength: 0)
            }

            sliderRow(
                label: ComposeWatermarkL10n.string("watermark.opacity.label", localeCode: localeCode),
                valueText: ComposeWatermarkL10n.format(
                    "watermark.opacity.value",
                    localeCode: localeCode,
                    Int64((options.opacity * 100).rounded())
                )
            ) {
                Slider(
                    value: $options.opacity,
                    in: WatermarkOptions.minOpacity...WatermarkOptions.maxOpacity,
                    step: 0.02
                )
                .controlSize(.small)
            }

            sliderRow(
                label: ComposeWatermarkL10n.string("watermark.angle.label", localeCode: localeCode),
                valueText: ComposeWatermarkL10n.format(
                    "watermark.angle.value",
                    localeCode: localeCode,
                    Int64(options.angleDegrees.rounded())
                )
            ) {
                Slider(
                    value: $options.angleDegrees,
                    in: WatermarkOptions.minAngleDegrees...WatermarkOptions.maxAngleDegrees,
                    step: 2
                )
                .controlSize(.small)
                .disabled(options.placement == .bottomBanner)
                .opacity(options.placement == .bottomBanner ? 0.45 : 1.0)
            }

            sliderRow(
                label: ComposeWatermarkL10n.string("watermark.scale.label", localeCode: localeCode),
                valueText: ComposeWatermarkL10n.format(
                    "watermark.scale.value",
                    localeCode: localeCode,
                    options.fontScale
                )
            ) {
                Slider(
                    value: $options.fontScale,
                    in: WatermarkOptions.minFontScale...WatermarkOptions.maxFontScale,
                    step: 0.1
                )
                .controlSize(.small)
            }
        }
        .padding(PlumeMetrics.space3)
        .background(cardShape.fill(palette.surfaceSubtle))
        .overlay(cardShape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private var recipientToggleLabel: String {
        if let recipientHint, !recipientHint.isEmpty {
            let clipped = recipientHint.count > 18 ? "\(recipientHint.prefix(17))…" : recipientHint
            return ComposeWatermarkL10n.format("watermark.toggle.recipient", localeCode: localeCode, clipped)
        }
        return ComposeWatermarkL10n.string("watermark.toggle.recipient_empty", localeCode: localeCode)
    }

    private func sliderRow<Content: View>(
        label: String,
        valueText: String,
        @ViewBuilder slider: () -> Content
    ) -> some View {
        HStack(spacing: PlumeMetrics.space2) {
            Text(label)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .frame(width: 48, alignment: .leading)

            slider()

            Text(valueText)
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.medium)
                .foregroundStyle(palette.inkPrimary)
                .frame(width: 38, alignment: .trailing)
        }
    }

    // MARK: - Footer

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

            let alreadyApplied = activeAttachment.map { isWatermarked($0.id) } ?? false
            Button {
                Task {
                    await applyToSelectedAttachment()
                }
            } label: {
                HStack(spacing: 6) {
                    if isProcessing {
                        ProgressView()
                            .controlSize(.mini)
                            .scaleEffect(0.75)
                            .tint(palette.inkOnAccent)
                    } else {
                        Image(systemName: "seal.fill")
                            .font(.system(size: 11, weight: .semibold))
                    }
                    Text(
                        isProcessing
                            ? ComposeWatermarkL10n.string("watermark.action.applying", localeCode: localeCode)
                            : ComposeWatermarkL10n.string(
                                alreadyApplied ? "watermark.action.reapply" : "watermark.action.apply",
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
            .disabled(isProcessing || activeAttachment == nil)
            .opacity((isProcessing || activeAttachment == nil) ? 0.5 : 1.0)
        }
    }

    @MainActor
    private func applyToSelectedAttachment() async {
        guard let att = activeAttachment, !isProcessing else { return }
        isProcessing = true
        statusMessage = nil
        statusIsError = false
        defer { isProcessing = false }

        if let res = await onApplyWatermark(att.id, options) {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                statusIsError = false
                let sizeStr = ComposeAttachment.formattedByteSize(res.byteSize)
                if ComposeWatermarkHelper.isPDFAttachment(att) {
                    if res.pageCount > 1 {
                        statusMessage = ComposeWatermarkL10n.format(
                            "watermark.feedback.success_pdf",
                            localeCode: localeCode,
                            Int64(res.pageCount),
                            sizeStr
                        )
                    } else {
                        statusMessage = ComposeWatermarkL10n.format(
                            "watermark.feedback.success_pdf_single",
                            localeCode: localeCode,
                            sizeStr
                        )
                    }
                } else {
                    statusMessage = ComposeWatermarkL10n.format(
                        "watermark.feedback.success_image",
                        localeCode: localeCode,
                        sizeStr
                    )
                }
            }
        } else {
            statusIsError = true
            statusMessage = ComposeWatermarkL10n.string("watermark.feedback.failed", localeCode: localeCode)
        }
    }
}
