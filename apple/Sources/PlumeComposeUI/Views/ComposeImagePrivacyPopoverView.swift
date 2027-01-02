import PlumeModels
import PlumeAppCore
import PlumeComposeKit
import SwiftUI

/// Observable in-memory photo fixture used when `PLUME_DEMO_ATTACHMENTS=budget` is active
/// in `--demo` mode so image privacy inspection & scrubbing work live without touching disk.
@Observable
@MainActor
final class ComposeImagePrivacyDemoState {
    static let demoPhotoId = UUID(uuidString: "A1000000-0000-0000-0000-000000000006")!

    var photoBytes: Data = ComposeImagePrivacyEngine.makeDemoImageWithGPS()
    var filename: String = ""
    var isCleaned: Bool = false
    var lastResult: ImageOptimizationResult? = nil

    func attachment(localeCode: String) -> ComposeAttachment {
        let resolvedName = filename.isEmpty
            ? ComposeImagePrivacyL10n.string("image_privacy.demo.filename", localeCode: localeCode)
            : filename
        return ComposeAttachment(
            id: Self.demoPhotoId,
            uploadId: "demo-att-6",
            filename: resolvedName,
            contentType: "image/jpeg",
            sizeBytes: photoBytes.count
        )
    }

    func inspect(filename: String) -> ImagePrivacyMetadataSummary {
        ComposeImagePrivacyEngine.inspect(data: photoBytes, filename: filename)
    }

    func optimize(options: ImagePrivacyOptions, localeCode: String) -> ImageOptimizationResult? {
        let currentName = filename.isEmpty
            ? ComposeImagePrivacyL10n.string("image_privacy.demo.filename", localeCode: localeCode)
            : filename
        guard let res = ComposeImagePrivacyEngine.scrubAndOptimize(
            data: photoBytes,
            filename: currentName,
            contentType: "image/jpeg",
            options: options
        ) else {
            return nil
        }
        photoBytes = res.data
        filename = res.filename
        isCleaned = res.after.isAlreadyCleaned || !res.after.hasGps
        lastResult = res
        return res
    }
}

/// Compact capsule trigger rendered in `ComposeAttachmentBudgetBarView` when image attachments
/// are present, opening `ComposeImagePrivacyPopoverView`.
struct ComposeImagePrivacyChipButton: View {
    let imageAttachments: [ComposeAttachment]
    let localeCode: String
    let compact: Bool
    let isShowingDemoPreview: Bool
    let demoState: ComposeImagePrivacyDemoState
    var onInspectImagePrivacy: ((ComposeAttachment) -> ImagePrivacyMetadataSummary?)? = nil
    var onIsImageCleaned: ((UUID) -> Bool)? = nil
    var onLastImageOptimizationResult: ((UUID) -> ImageOptimizationResult?)? = nil
    var onOptimizeImage: ((UUID, ImagePrivacyOptions) async -> ImageOptimizationResult?)? = nil
    var store: AppStore? = nil
    var composeSubject: String = ""
    var composeBody: String = ""
    var loadSourceData: ((ComposeAttachment) -> Data?)? = nil
    var onInsertCoverNote: ((String) -> Void)? = nil
    var onOptimizeAllImages: ((ImagePrivacyOptions) async -> (processed: Int, savedBytes: Int))? = nil

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showPopover: Bool = false

    private func inspectSummary(for attachment: ComposeAttachment) -> ImagePrivacyMetadataSummary {
        if isShowingDemoPreview && attachment.id == ComposeImagePrivacyDemoState.demoPhotoId {
            return demoState.inspect(filename: attachment.filename)
        }
        if let provided = onInspectImagePrivacy?(attachment) {
            return provided
        }
        if let path = attachment.path, !path.isEmpty, FileManager.default.isReadableFile(atPath: path) {
            return ComposeImagePrivacyEngine.inspect(fileURL: URL(fileURLWithPath: path))
        }
        return .unsupported(byteSize: attachment.sizeBytes)
    }

    private func isCleaned(id: UUID) -> Bool {
        if isShowingDemoPreview && id == ComposeImagePrivacyDemoState.demoPhotoId {
            return demoState.isCleaned
        }
        return onIsImageCleaned?(id) ?? false
    }

    var body: some View {
        let allCleaned = imageAttachments.allSatisfy { att in
            isCleaned(id: att.id) || inspectSummary(for: att).isAlreadyCleaned
        }
        let hasGps = imageAttachments.contains { att in
            !isCleaned(id: att.id) && inspectSummary(for: att).hasGps
        }
        let fg: Color = allCleaned ? palette.accentSuccess : (hasGps ? palette.accentWarning : palette.accentPrimary)
        let bg: Color = allCleaned ? palette.accentSuccessSoft : (hasGps ? palette.accentWarningSoft : palette.accentPrimarySoft)
        let icon = allCleaned ? "checkmark.shield.fill" : "shield.lefthalf.filled"
        let titleKey = compact
            ? "image_privacy.chip.compact"
            : (allCleaned ? "image_privacy.chip.clean" : (hasGps ? "image_privacy.chip.gps_risk" : "image_privacy.chip.scrub"))

        Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                showPopover.toggle()
            }
        } label: {
            HStack(spacing: 4) {
                if hasGps && !allCleaned {
                    Circle()
                        .fill(palette.accentDanger)
                        .frame(width: 5, height: 5)
                }
                Image(systemName: icon)
                    .font(.system(size: 10, weight: .semibold))
                Text(ComposeImagePrivacyL10n.string(titleKey, localeCode: localeCode))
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
        .help(ComposeImagePrivacyL10n.string("image_privacy.chip.help", localeCode: localeCode))
        .popover(isPresented: $showPopover, arrowEdge: .bottom) {
            ComposeImagePrivacyPopoverView(
                imageAttachments: imageAttachments,
                localeCode: localeCode,
                store: store,
                composeSubject: composeSubject,
                composeBody: composeBody,
                isShowingDemoPreview: isShowingDemoPreview,
                loadSourceData: { att in
                    if isShowingDemoPreview && att.id == ComposeImagePrivacyDemoState.demoPhotoId {
                        return demoState.photoBytes
                    }
                    return loadSourceData?(att)
                },
                onInsertCoverNote: onInsertCoverNote,
                inspectSummary: { inspectSummary(for: $0) },
                isCleaned: { isCleaned(id: $0) },
                lastResult: { attId in
                    isShowingDemoPreview && attId == ComposeImagePrivacyDemoState.demoPhotoId
                        ? demoState.lastResult
                        : onLastImageOptimizationResult?(attId)
                },
                onOptimizeSingle: { id, options in
                    if isShowingDemoPreview && id == ComposeImagePrivacyDemoState.demoPhotoId {
                        return demoState.optimize(options: options, localeCode: localeCode)
                    }
                    return await onOptimizeImage?(id, options)
                },
                onOptimizeAll: { options in
                    if isShowingDemoPreview {
                        guard let res = demoState.optimize(options: options, localeCode: localeCode) else {
                            return (0, 0)
                        }
                        return (1, res.savedBytes)
                    }
                    return await onOptimizeAllImages?(options) ?? (0, 0)
                }
            )
        }
    }
}

/// Atelier popover presenting per-image EXIF/GPS inspection, stripping toggles,
/// resize presets, JPEG quality control, and single/batch scrub actions.
struct ComposeImagePrivacyPopoverView: View {
    let imageAttachments: [ComposeAttachment]
    let localeCode: String
    var store: AppStore? = nil
    var composeSubject: String = ""
    var composeBody: String = ""
    var isShowingDemoPreview: Bool = false
    var loadSourceData: ((ComposeAttachment) -> Data?)? = nil
    var onInsertCoverNote: ((String) -> Void)? = nil
    let inspectSummary: (ComposeAttachment) -> ImagePrivacyMetadataSummary
    let isCleaned: (UUID) -> Bool
    let lastResult: (UUID) -> ImageOptimizationResult?
    let onOptimizeSingle: (UUID, ImagePrivacyOptions) async -> ImageOptimizationResult?
    let onOptimizeAll: (ImagePrivacyOptions) async -> (processed: Int, savedBytes: Int)

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var options = ImagePrivacyOptions()
    @State private var isProcessing: Bool = false
    @State private var processingAttachmentId: UUID? = nil
    @State private var statusMessage: String? = nil
    @State private var statusIsError: Bool = false
    @State var ocrScanResults: [UUID: ComposeImageOcrScanResult] = [:]
    @State var ocrAuditReports: [UUID: ComposeImageOcrAuditReport] = [:]
    @State var selectedOcrAttachmentId: UUID? = nil
    @State var ocrTargetLanguage: ComposeImageOcrTargetLanguage = .auto
    @State var isOcrScanning: Bool = false
    @State var isOcrAiAuditing: Bool = false
    @State var isOcrTranslating: Bool = false
    @State var ocrErrorMessage: String? = nil
    @State var showOcrAiStudio: Bool = false

    private var summariesById: [UUID: ImagePrivacyMetadataSummary] {
        var map: [UUID: ImagePrivacyMetadataSummary] = [:]
        for att in imageAttachments {
            map[att.id] = inspectSummary(att)
        }
        return map
    }

    private var anyHasGps: Bool {
        imageAttachments.contains { att in
            !isCleaned(att.id) && (summariesById[att.id]?.hasGps ?? false)
        }
    }

    private var riskyCount: Int {
        imageAttachments.reduce(0) { count, att in
            if isCleaned(att.id) { return count }
            let s = summariesById[att.id]
            return count + ((s?.hasSensitiveMetadata ?? false) ? 1 : 0)
        }
    }

    private var allCleaned: Bool {
        !imageAttachments.isEmpty && imageAttachments.allSatisfy { att in
            isCleaned(att.id) || (summariesById[att.id]?.isAlreadyCleaned ?? false)
        }
    }

    private var canRunAction: Bool {
        !imageAttachments.isEmpty
            && !isProcessing
            && (options.stripGps || options.stripExifAndDevice || options.preset != .original)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            headerSection

            if imageAttachments.isEmpty {
                emptyStateView
            } else {
                attachmentListSection
                controlsCard
                ocrGuardDrawerSection
                footerSection
            }
        }
        .padding(PlumeMetrics.space4)
        .frame(width: 376)
        .background(palette.surfaceFloating)
        .onChange(of: options.preset) { _, newPreset in
            options.jpegQuality = newPreset.defaultQuality
        }
        .task {
            await runInitialOcrScanIfNeeded()
        }
        .sheet(isPresented: $showOcrAiStudio) {
            ocrAiStudioSheet
        }
    }

    // MARK: - Header

    private var headerSection: some View {
        HStack(alignment: .center, spacing: PlumeMetrics.space2) {
            Image(systemName: allCleaned ? "checkmark.shield.fill" : "shield.lefthalf.filled")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(
                    allCleaned
                        ? palette.accentSuccess
                        : (anyHasGps ? palette.accentWarning : palette.accentPrimary)
                )
                .frame(width: 28, height: 28)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .fill(
                            allCleaned
                                ? palette.accentSuccessSoft
                                : (anyHasGps ? palette.accentWarningSoft : palette.accentPrimarySoft)
                        )
                )

            VStack(alignment: .leading, spacing: 2) {
                Text(ComposeImagePrivacyL10n.string("image_privacy.popover.title", localeCode: localeCode))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)

                Text(subtitleText)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(
                        allCleaned
                            ? palette.accentSuccess
                            : (anyHasGps ? palette.accentWarning : palette.inkSecondary)
                    )
                    .lineLimit(1)
            }

            Spacer(minLength: 0)
        }
    }

    private var subtitleText: String {
        if allCleaned {
            return ComposeImagePrivacyL10n.string("image_privacy.popover.subtitle_clean", localeCode: localeCode)
        }
        if anyHasGps {
            return ComposeImagePrivacyL10n.string("image_privacy.popover.subtitle_gps", localeCode: localeCode)
        }
        return ComposeImagePrivacyL10n.format(
            "image_privacy.popover.subtitle_risk",
            localeCode: localeCode,
            Int64(max(1, riskyCount))
        )
    }

    private var emptyStateView: some View {
        Text(ComposeImagePrivacyL10n.string("image_privacy.popover.empty", localeCode: localeCode))
            .plumeFont(PlumeTypography.callout)
            .foregroundStyle(palette.inkSecondary)
            .padding(.vertical, PlumeMetrics.space3)
    }

    // MARK: - Image List

    private var attachmentListSection: some View {
        let content = VStack(spacing: PlumeMetrics.space2) {
            ForEach(imageAttachments) { att in
                attachmentRow(att, summary: summariesById[att.id])
            }
        }

        return Group {
            if imageAttachments.count > 2 {
                ScrollView {
                    content
                }
                .frame(maxHeight: 168)
            } else {
                content
            }
        }
    }

    private func attachmentRow(
        _ att: ComposeAttachment,
        summary: ImagePrivacyMetadataSummary?
    ) -> some View {
        let cleaned = isCleaned(att.id) || (summary?.isAlreadyCleaned ?? false)
        let result = lastResult(att.id)
        let rowShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
        let isBusy = isProcessing && (processingAttachmentId == nil || processingAttachmentId == att.id)

        return HStack(alignment: .center, spacing: PlumeMetrics.space2) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Image(systemName: "photo")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(cleaned ? palette.accentSuccess : palette.accentPrimary)

                    Text(att.filename)
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                        .truncationMode(.middle)

                    Spacer(minLength: 4)

                    Text(sizeAndDimensionsText(att: att, summary: summary))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                        .fixedSize()
                }

                metadataPillsRow(att: att, summary: summary, cleaned: cleaned, result: result)
            }

            Button {
                Task {
                    await runSingleOptimization(for: att.id)
                }
            } label: {
                Text(
                    ComposeImagePrivacyL10n.string(
                        cleaned ? "image_privacy.item.reapply_single" : "image_privacy.item.scrub_single",
                        localeCode: localeCode
                    )
                )
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .foregroundStyle(cleaned ? palette.inkSecondary : palette.accentPrimary)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(
                    Capsule().fill(cleaned ? palette.surfaceSubtle : palette.accentPrimarySoft)
                )
                .overlay(
                    Capsule().strokeBorder(
                        cleaned ? palette.borderSubtle : palette.accentPrimary.opacity(0.28),
                        lineWidth: 0.75
                    )
                )
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
            .focusEffectDisabled()
            .disabled(!canRunAction || isBusy)
            .fixedSize()
        }
        .padding(.horizontal, PlumeMetrics.space2 + 2)
        .padding(.vertical, PlumeMetrics.space2)
        .background(rowShape.fill(palette.surfaceCard))
        .overlay(
            rowShape.strokeBorder(
                cleaned
                    ? palette.accentSuccess.opacity(0.28)
                    : ((summary?.hasGps ?? false) ? palette.accentWarning.opacity(0.32) : palette.borderSubtle),
                lineWidth: 1
            )
        )
    }

    private func metadataPillsRow(
        att: ComposeAttachment,
        summary: ImagePrivacyMetadataSummary?,
        cleaned: Bool,
        result: ImageOptimizationResult?
    ) -> some View {
        HStack(spacing: 5) {
            if cleaned {
                badgePill(
                    icon: "checkmark.circle.fill",
                    text: ComposeImagePrivacyL10n.string("image_privacy.item.clean_badge", localeCode: localeCode),
                    fg: palette.accentSuccess,
                    bg: palette.accentSuccessSoft
                )
                if let result, result.savedBytes > 0 {
                    badgePill(
                        icon: "arrow.down.right",
                        text: ComposeImagePrivacyL10n.format(
                            "image_privacy.item.saved_badge",
                            localeCode: localeCode,
                            ComposeAttachment.formattedByteSize(result.savedBytes)
                        ),
                        fg: palette.accentPrimary,
                        bg: palette.accentPrimarySoft
                    )
                }
            } else if let summary {
                if summary.hasGps {
                    let gpsLabel = summary.gpsSummary ?? "GPS"
                    badgePill(
                        icon: "location.fill",
                        text: ComposeImagePrivacyL10n.format("image_privacy.item.gps_badge", localeCode: localeCode, gpsLabel),
                        fg: palette.accentDanger,
                        bg: palette.accentDangerSoft
                    )
                }
                if let camera = summary.cameraModel {
                    badgePill(
                        icon: "camera.fill",
                        text: ComposeImagePrivacyL10n.format("image_privacy.item.camera_badge", localeCode: localeCode, camera),
                        fg: palette.inkSecondary,
                        bg: palette.surfaceSubtle
                    )
                } else if let ts = summary.captureTimestamp {
                    badgePill(
                        icon: "clock",
                        text: ComposeImagePrivacyL10n.format("image_privacy.item.timestamp_badge", localeCode: localeCode, ts),
                        fg: palette.inkSecondary,
                        bg: palette.surfaceSubtle
                    )
                } else if summary.sensitiveTagCount > 0 {
                    badgePill(
                        icon: "tag.fill",
                        text: ComposeImagePrivacyL10n.format(
                            "image_privacy.item.tags_count",
                            localeCode: localeCode,
                            Int64(summary.sensitiveTagCount)
                        ),
                        fg: palette.accentWarning,
                        bg: palette.accentWarningSoft
                    )
                }
            } else {
                Text(ComposeImagePrivacyL10n.string("image_privacy.item.unreadable_hint", localeCode: localeCode))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                    .lineLimit(1)
            }

            Spacer(minLength: 0)
        }
    }

    private func badgePill(icon: String, text: String, fg: Color, bg: Color) -> some View {
        HStack(spacing: 3) {
            Image(systemName: icon)
                .font(.system(size: 8.5, weight: .semibold))
            Text(text)
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.medium)
                .lineLimit(1)
        }
        .foregroundStyle(fg)
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(Capsule().fill(bg))
    }

    private func sizeAndDimensionsText(
        att: ComposeAttachment,
        summary: ImagePrivacyMetadataSummary?
    ) -> String {
        if let summary, summary.pixelWidth > 0, summary.pixelHeight > 0 {
            return "\(summary.dimensionsLabel) · \(att.formattedSize)"
        }
        return att.formattedSize
    }

    // MARK: - Controls Card

    private var controlsCard: some View {
        let cardShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
            Toggle(isOn: $options.stripGps) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(ComposeImagePrivacyL10n.string("image_privacy.toggle.strip_gps", localeCode: localeCode))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.inkPrimary)
                    Text(ComposeImagePrivacyL10n.string("image_privacy.toggle.strip_gps_detail", localeCode: localeCode))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                }
            }
            .toggleStyle(.switch)
            .controlSize(.small)

            Toggle(isOn: $options.stripExifAndDevice) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(ComposeImagePrivacyL10n.string("image_privacy.toggle.strip_exif", localeCode: localeCode))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.inkPrimary)
                    Text(ComposeImagePrivacyL10n.string("image_privacy.toggle.strip_exif_detail", localeCode: localeCode))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                }
            }
            .toggleStyle(.switch)
            .controlSize(.small)

            Divider()
                .overlay(palette.borderSubtle)

            VStack(alignment: .leading, spacing: 6) {
                Text(ComposeImagePrivacyL10n.string("image_privacy.preset.label", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkSecondary)

                Picker("", selection: $options.preset) {
                    ForEach(ImageCompressionPreset.allCases) { preset in
                        Text(preset.localizedShortLabel(localeCode: localeCode)).tag(preset)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }

            HStack(spacing: PlumeMetrics.space2) {
                Text(ComposeImagePrivacyL10n.string("image_privacy.quality.label", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)

                Slider(value: $options.jpegQuality, in: 0.50...0.95, step: 0.05)
                    .controlSize(.small)

                Text(
                    ComposeImagePrivacyL10n.format(
                        "image_privacy.quality.value",
                        localeCode: localeCode,
                        Int64((options.jpegQuality * 100).rounded())
                    )
                )
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.medium)
                .foregroundStyle(palette.inkPrimary)
                .frame(width: 34, alignment: .trailing)
            }
        }
        .padding(PlumeMetrics.space3)
        .background(cardShape.fill(palette.surfaceSubtle))
        .overlay(cardShape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Footer

    private var footerSection: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            if let statusMessage {
                Text(statusMessage)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(statusIsError ? palette.accentDanger : palette.accentSuccess)
                    .lineLimit(2)
            } else if !options.stripGps && !options.stripExifAndDevice && options.preset == .original {
                Text(ComposeImagePrivacyL10n.string("image_privacy.feedback.nothing_to_do", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkTertiary)
            }

            HStack {
                Spacer(minLength: 0)

                Button {
                    Task {
                        await runPrimaryOptimization()
                    }
                } label: {
                    HStack(spacing: 6) {
                        if isProcessing {
                            ProgressView()
                                .controlSize(.mini)
                                .scaleEffect(0.75)
                                .tint(palette.inkOnAccent)
                        } else {
                            Image(systemName: "shield.checkered")
                                .font(.system(size: 11.5, weight: .semibold))
                        }
                        Text(primaryButtonTitle)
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
                .disabled(!canRunAction)
                .opacity(canRunAction ? 1.0 : 0.45)
            }
        }
    }

    private var primaryButtonTitle: String {
        if isProcessing {
            return ComposeImagePrivacyL10n.string("image_privacy.action.processing", localeCode: localeCode)
        }
        if imageAttachments.count <= 1 {
            return ComposeImagePrivacyL10n.string("image_privacy.action.scrub_one", localeCode: localeCode)
        }
        return ComposeImagePrivacyL10n.format(
            "image_privacy.action.scrub_all",
            localeCode: localeCode,
            Int64(imageAttachments.count)
        )
    }

    // MARK: - Actions

    @MainActor
    private func runSingleOptimization(for id: UUID) async {
        guard canRunAction else { return }
        isProcessing = true
        processingAttachmentId = id
        statusMessage = nil
        statusIsError = false
        defer {
            isProcessing = false
            processingAttachmentId = nil
        }

        if let result = await onOptimizeSingle(id, options) {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                statusIsError = false
                if result.savedBytes > 0 {
                    statusMessage = ComposeImagePrivacyL10n.format(
                        "image_privacy.feedback.success_saved",
                        localeCode: localeCode,
                        Int64(result.removedSensitiveTagCount),
                        ComposeAttachment.formattedByteSize(result.savedBytes)
                    )
                } else {
                    statusMessage = ComposeImagePrivacyL10n.format(
                        "image_privacy.feedback.success_clean",
                        localeCode: localeCode,
                        Int64(result.removedSensitiveTagCount)
                    )
                }
            }
        } else {
            statusIsError = true
            statusMessage = ComposeImagePrivacyL10n.string("image_privacy.feedback.failed", localeCode: localeCode)
        }
    }

    @MainActor
    private func runPrimaryOptimization() async {
        guard canRunAction else { return }
        if imageAttachments.count == 1, let onlyId = imageAttachments.first?.id {
            await runSingleOptimization(for: onlyId)
            return
        }

        isProcessing = true
        processingAttachmentId = nil
        statusMessage = nil
        statusIsError = false
        defer { isProcessing = false }

        let outcome = await onOptimizeAll(options)
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            if outcome.processed > 0 {
                statusIsError = false
                if outcome.savedBytes > 0 {
                    statusMessage = ComposeImagePrivacyL10n.format(
                        "image_privacy.feedback.batch_saved",
                        localeCode: localeCode,
                        Int64(outcome.processed),
                        ComposeAttachment.formattedByteSize(outcome.savedBytes)
                    )
                } else {
                    statusMessage = ComposeImagePrivacyL10n.format(
                        "image_privacy.feedback.batch_clean",
                        localeCode: localeCode,
                        Int64(outcome.processed)
                    )
                }
            } else {
                statusIsError = true
                statusMessage = ComposeImagePrivacyL10n.string("image_privacy.feedback.failed", localeCode: localeCode)
            }
        }
    }
}
