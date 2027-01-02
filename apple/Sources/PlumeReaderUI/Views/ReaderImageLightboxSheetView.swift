import AppKit
import PlumeModels
import PlumeAppCore
import PlumeReaderKit
import SwiftUI
import UniformTypeIdentifiers

/// 920×640 Atelier Lightbox Viewer for inspecting, zooming, rotating, copying, and exporting email images.
package struct ReaderImageLightboxSheetView: View {
    package let detail: MessageDetail
    package let items: [ReaderImageItem]
    package let initialIndex: Int
    @Bindable package var store: AppStore

    @Environment(\.dismiss) var dismiss
    @Environment(\.openWindow) var openWindow
    @Environment(\.openSettings) var openSettings
    @Environment(\.plumePalette) var palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @FocusState private var isStageFocused: Bool

    @State private var currentIndex: Int
    @State private var zoomPreset: ReaderImageZoomPreset = .fit
    @State var rotationDegrees: Int = 0
    @State private var panOffset: CGSize = .zero
    @GestureState private var dragTranslation: CGSize = .zero

    @State private var payloads: [String: ReaderLoadedImagePayload] = [:]
    @State private var loadingIds: Set<String> = []
    @State private var errorMessages: [String: String] = [:]
    @State private var confirmedRiskIds: Set<String> = []
    @State private var isSavingAll = false
    @State var feedbackMessage: String?
    @State var feedbackIsError = false
    @State var aiDecoderState = ReaderImageAiDecoderState()

    package init(
        detail: MessageDetail,
        items: [ReaderImageItem],
        initialIndex: Int,
        store: AppStore
    ) {
        self.detail = detail
        self.items = items
        self.initialIndex = initialIndex
        self.store = store
        let clamped = items.isEmpty ? 0 : min(max(0, initialIndex), items.count - 1)
        _currentIndex = State(initialValue: clamped)
    }

    var localeCode: String { store.effectiveLocaleCode }
    var currentItem: ReaderImageItem? {
        items.indices.contains(currentIndex) ? items[currentIndex] : nil
    }
    var currentPayload: ReaderLoadedImagePayload? {
        currentItem.flatMap { payloads[$0.id] }
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerToolbar
            Divider().overlay(palette.borderSubtle)

            if let item = currentItem, let payload = currentPayload, payload.isDemoPreview {
                demoPreviewBanner(for: item)
                Divider().overlay(palette.borderSubtle)
            }

            HStack(spacing: 0) {
                stageCanvas
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                if aiDecoderState.isDrawerOpen {
                    Divider().overlay(palette.borderSubtle)
                    aiDecodeDrawerView
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            if let feedbackMessage {
                Divider().overlay(palette.borderSubtle)
                feedbackBar(feedbackMessage, isError: feedbackIsError)
            }

            Divider().overlay(palette.borderSubtle)
            bottomFilmstripBar
        }
        .frame(width: aiDecoderState.isDrawerOpen ? 1040 : 920, height: 640)
        .animation(PlumeMotion.adaptive(PlumeMotion.standard, reduceMotion: reduceMotion), value: aiDecoderState.isDrawerOpen)
        .background(palette.canvasDetail)
        .focusable()
        .focusEffectDisabled()
        .focused($isStageFocused)
        .onAppear {
            isStageFocused = true
        }
        .onExitCommand { dismiss() }
        .onKeyPress(.leftArrow) {
            stepIndex(-1)
            return .handled
        }
        .onKeyPress(.rightArrow) {
            stepIndex(1)
            return .handled
        }
        .onKeyPress(characters: CharacterSet(charactersIn: "+=")) { _ in
            stepZoom(1)
            return .handled
        }
        .onKeyPress(characters: CharacterSet(charactersIn: "-_")) { _ in
            stepZoom(-1)
            return .handled
        }
        .onKeyPress(characters: CharacterSet(charactersIn: "0")) { _ in
            resetViewTransform()
            return .handled
        }
        .onKeyPress(characters: CharacterSet(charactersIn: "rR")) { _ in
            rotateClockwise()
            return .handled
        }
        .task(id: currentItem?.id ?? "") {
            await loadCurrentAndAdjacentIfSafe()
        }
        .task(id: aiDecodeTriggerKey) {
            await handleAutoDecodeTrigger()
        }
        .sheet(isPresented: $aiDecoderState.isReplySheetPresented) {
            aiReplySheetView
        }
    }

    // MARK: - Top Toolbar

    private var headerToolbar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            metadataCluster
                .frame(minWidth: 140, maxWidth: .infinity, alignment: .leading)
            navigationControls
                .fixedSize(horizontal: true, vertical: false)
            zoomAndRotateControls
                .fixedSize(horizontal: true, vertical: false)
            exportControls
                .fixedSize(horizontal: true, vertical: false)
            aiDecodeToolbarButton
                .fixedSize(horizontal: true, vertical: false)
            PlumeIconButton(
                systemImage: "xmark",
                size: 28,
                iconSize: 11,
                helpText: l("reader_gallery.lightbox.close"),
                accessibilityLabelText: l("reader_gallery.lightbox.close")
            ) { dismiss() }
            .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.canvasDetail)
    }

    private var metadataCluster: some View {
        HStack(spacing: PlumeMetrics.space2 + 2) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(palette.accentPrimarySoft)
                Image(systemName: "photo.stack.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
            }
            .frame(width: 30, height: 30)

            if let item = currentItem {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(item.displayName)
                            .plumeFont(PlumeTypography.cardTitle)
                            .foregroundStyle(palette.inkPrimary)
                            .lineLimit(1)
                            .truncationMode(.middle)

                        metaCapsule(item.formatBadge, tint: palette.accentPrimary, bg: palette.accentPrimarySoft)
                    }

                    HStack(spacing: 6) {
                        let dimText = currentPayload.map {
                            ReaderImageGalleryEngine.formatDimensions(width: $0.pixelWidth, height: $0.pixelHeight)
                        } ?? "—"
                        let sizeText = AttachmentSizeFormatter.format(bytes: item.sizeBytes, locale: store.effectiveLocale)
                        let counterText = lf("reader_gallery.lightbox.index_counter", currentIndex + 1, items.count)

                        Text("\(dimText) · \(sizeText) · \(counterText)")
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkSecondary)
                    }
                }
            }
        }
    }

    private var navigationControls: some View {
        HStack(spacing: 2) {
            PlumeIconButton(
                systemImage: "chevron.left",
                isDisabled: items.count <= 1,
                size: 26,
                iconSize: 11.5,
                helpText: l("reader_gallery.lightbox.previous"),
                accessibilityLabelText: l("reader_gallery.lightbox.previous")
            ) { stepIndex(-1) }

            PlumeIconButton(
                systemImage: "chevron.right",
                isDisabled: items.count <= 1,
                size: 26,
                iconSize: 11.5,
                helpText: l("reader_gallery.lightbox.next"),
                accessibilityLabelText: l("reader_gallery.lightbox.next")
            ) { stepIndex(1) }
        }
    }

    private var zoomAndRotateControls: some View {
        HStack(spacing: 4) {
            PlumeIconButton(
                systemImage: "minus.magnifyingglass",
                isDisabled: zoomPreset == .fit || currentPayload == nil,
                size: 26,
                iconSize: 12,
                helpText: l("reader_gallery.lightbox.zoom_out"),
                accessibilityLabelText: l("reader_gallery.lightbox.zoom_out")
            ) { stepZoom(-1) }

            Text(zoomPreset.localizedTitle(localeCode: localeCode))
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkPrimary)
                .frame(minWidth: 38)
                .padding(.horizontal, 6)
                .padding(.vertical, 4)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1).fill(palette.surfaceSubtle))

            PlumeIconButton(
                systemImage: "plus.magnifyingglass",
                isDisabled: zoomPreset == .x200 || currentPayload == nil,
                size: 26,
                iconSize: 12,
                helpText: l("reader_gallery.lightbox.zoom_in"),
                accessibilityLabelText: l("reader_gallery.lightbox.zoom_in")
            ) { stepZoom(1) }

            PlumeIconButton(
                systemImage: "arrow.up.left.and.arrow.down.right",
                isDisabled: (zoomPreset == .fit && rotationDegrees == 0 && panOffset == .zero) || currentPayload == nil,
                size: 26,
                iconSize: 11.5,
                helpText: l("reader_gallery.lightbox.zoom_reset"),
                accessibilityLabelText: l("reader_gallery.lightbox.zoom_reset")
            ) { resetViewTransform() }

            PlumeIconButton(
                systemImage: "rotate.right",
                isDisabled: currentPayload == nil,
                size: 26,
                iconSize: 12,
                helpText: l("reader_gallery.lightbox.rotate"),
                accessibilityLabelText: l("reader_gallery.lightbox.rotate")
            ) { rotateClockwise() }
        }
    }

    private var exportControls: some View {
        HStack(spacing: 6) {
            PlumeSubtlePillButton(
                title: l("reader_gallery.lightbox.copy"),
                systemImage: "doc.on.doc",
                isDisabled: currentPayload == nil
            ) { copyCurrentImage() }
            .keyboardShortcut("c", modifiers: .command)

            PlumeSubtlePillButton(
                title: l("reader_gallery.lightbox.save"),
                systemImage: "square.and.arrow.down",
                isDisabled: currentPayload == nil
            ) { saveCurrentImage() }

            if items.count > 1 {
                PlumeSubtlePillButton(
                    title: l("reader_gallery.lightbox.save_all"),
                    systemImage: "square.and.arrow.down.on.square",
                    isLoading: isSavingAll
                ) { Task { await saveAllImages() } }
            }
        }
    }

    // MARK: - Stage Canvas

    private var stageCanvas: some View {
        GeometryReader { proxy in
            ZStack {
                (palette.isDark ? Color.black.opacity(0.36) : palette.surfaceSubtle)

                if let item = currentItem {
                    if item.requiresSafetyConfirmation && !confirmedRiskIds.contains(item.id) {
                        safetyGateCard(for: item)
                    } else if let payload = payloads[item.id] {
                        interactiveImageStage(payload: payload, viewport: proxy.size)
                    } else if loadingIds.contains(item.id) {
                        VStack(spacing: PlumeMetrics.space2) {
                            ProgressView().controlSize(.regular)
                            Text(l("reader_gallery.lightbox.loading"))
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(palette.inkSecondary)
                        }
                    } else if let err = errorMessages[item.id] {
                        errorRetryCard(message: err, item: item)
                    }
                }
            }
            .clipped()
        }
    }

    private func interactiveImageStage(payload: ReaderLoadedImagePayload, viewport: CGSize) -> some View {
        let padding: CGFloat = 32
        let availW = max(120, viewport.width - padding * 2)
        let availH = max(120, viewport.height - padding * 2)
        let isQuarterTurn = (rotationDegrees % 180) != 0
        let rawW = max(1, CGFloat(payload.pixelWidth))
        let rawH = max(1, CGFloat(payload.pixelHeight))
        let orientedW = isQuarterTurn ? rawH : rawW
        let orientedH = isQuarterTurn ? rawW : rawH
        let fitScale = min(availW / orientedW, availH / orientedH)
        let activeScale = zoomPreset.scaleFactor ?? fitScale
        let displayW = rawW * activeScale
        let displayH = rawH * activeScale
        let orientedDisplayW = isQuarterTurn ? displayH : displayW
        let orientedDisplayH = isQuarterTurn ? displayW : displayH
        let effectiveOffset = CGSize(
            width: panOffset.width + dragTranslation.width,
            height: panOffset.height + dragTranslation.height
        )

        return ZStack {
            Image(nsImage: payload.image)
                .resizable()
                .interpolation(.high)
                .frame(width: displayW, height: displayH)
                .rotationEffect(.degrees(Double(rotationDegrees)))
                .shadow(color: Color.black.opacity(palette.isDark ? 0.45 : 0.14), radius: 18, x: 0, y: 8)

            if aiDecoderState.isDrawerOpen {
                ocrBoundingBoxOverlay(stageSize: CGSize(width: orientedDisplayW, height: orientedDisplayH))
            }
        }
        .frame(width: orientedDisplayW, height: orientedDisplayH)
        .offset(effectiveOffset)
        .animation(PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion), value: zoomPreset)
        .animation(PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion), value: rotationDegrees)
            .gesture(
                DragGesture()
                    .updating($dragTranslation) { value, state, _ in
                        guard zoomPreset != .fit else { return }
                        state = value.translation
                    }
                    .onEnded { value in
                        guard zoomPreset != .fit else { return }
                        panOffset = CGSize(
                            width: panOffset.width + value.translation.width,
                            height: panOffset.height + value.translation.height
                        )
                    }
            )
            .onTapGesture(count: 2) {
                if zoomPreset == .fit {
                    zoomPreset = .x150
                } else {
                    resetViewTransform()
                }
            }
    }

    private func safetyGateCard(for item: ReaderImageItem) -> some View {
        VStack(spacing: PlumeMetrics.space3) {
            Image(systemName: "exclamationmark.shield.fill")
                .font(.system(size: 32, weight: .semibold))
                .foregroundStyle(palette.accentDanger)
            Text(l("reader_gallery.lightbox.risk_title"))
                .plumeFont(PlumeTypography.cardTitle)
                .foregroundStyle(palette.inkPrimary)
            Text(l("reader_gallery.lightbox.risk_message"))
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)
            PlumeSubtlePillButton(
                title: l("reader_gallery.lightbox.risk_confirm"),
                systemImage: "checkmark.shield",
                prominentTint: palette.accentDanger
            ) {
                confirmedRiskIds.insert(item.id)
                Task { await loadImage(item, force: true) }
            }
        }
        .padding(PlumeMetrics.space6)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func errorRetryCard(message: String, item: ReaderImageItem) -> some View {
        VStack(spacing: PlumeMetrics.space3) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 28, weight: .semibold))
                .foregroundStyle(palette.accentWarning)
            Text(message)
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 440)
            PlumeSubtlePillButton(
                title: l("reader_gallery.lightbox.retry"),
                systemImage: "arrow.clockwise"
            ) {
                Task { await loadImage(item, force: true) }
            }
        }
        .padding(PlumeMetrics.space5)
    }

    // MARK: - Bottom Filmstrip & Hints

    private var bottomFilmstripBar: some View {
        VStack(spacing: PlumeMetrics.space2) {
            if items.count > 1 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: PlumeMetrics.space2) {
                        ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                            filmstripThumb(item: item, index: index)
                        }
                    }
                    .padding(.horizontal, PlumeMetrics.space4)
                }
            }

            HStack {
                Text(l("reader_gallery.lightbox.shortcuts_hint"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                Spacer()
            }
            .padding(.horizontal, PlumeMetrics.space4)
        }
        .padding(.vertical, PlumeMetrics.space2)
        .background(palette.canvasDetail)
    }

    private func filmstripThumb(item: ReaderImageItem, index: Int) -> some View {
        let isSelected = index == currentIndex
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return Button {
            selectIndex(index)
        } label: {
            ZStack {
                if let payload = payloads[item.id] {
                    Image(nsImage: payload.image)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } else {
                    palette.surfaceSubtle
                    Image(systemName: item.requiresSafetyConfirmation ? "exclamationmark.shield" : "photo")
                        .font(.system(size: 13))
                        .foregroundStyle(item.requiresSafetyConfirmation ? palette.accentDanger : palette.inkTertiary)
                }
            }
            .frame(width: 64, height: 46)
            .clipShape(shape)
            .overlay(
                shape.strokeBorder(
                    isSelected ? palette.accentPrimary : palette.borderSubtle,
                    lineWidth: isSelected ? 2 : 1
                )
            )
            .opacity(isSelected ? 1.0 : 0.72)
        }
        .buttonStyle(PlumePressButtonStyle())
        .help(item.displayName)
    }

    private func demoPreviewBanner(for item: ReaderImageItem) -> some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "sparkles.rectangle.stack")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.accentPrimary)
            Text(lf("reader_gallery.lightbox.demo_banner", item.displayName))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(1)
            Spacer()
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, 6)
        .background(palette.accentPrimarySoft.opacity(0.55))
    }

    private func feedbackBar(_ message: String, isError: Bool) -> some View {
        HStack(spacing: 6) {
            Image(systemName: isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .font(.system(size: 11.5))
                .foregroundStyle(isError ? palette.accentDanger : palette.accentSuccess)
            Text(message)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)
            Spacer()
            Button { feedbackMessage = nil } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(palette.inkTertiary)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, 6)
        .background(isError ? palette.accentDangerSoft : palette.accentSuccessSoft)
    }

    private func metaCapsule(_ text: String, tint: Color, bg: Color) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(tint)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule().fill(bg))
            .fixedSize(horizontal: true, vertical: false)
    }

    // MARK: - Actions & State Transitions

    private func stepIndex(_ delta: Int) {
        guard items.count > 1 else { return }
        let target = ReaderImageGalleryEngine.wrappedIndex(
            current: currentIndex,
            delta: delta,
            count: items.count
        )
        PlumeMotion.perform(PlumeMotion.keyboard, reduceMotion: reduceMotion) {
            currentIndex = target
            zoomPreset = .fit
            rotationDegrees = 0
            panOffset = .zero
            aiDecoderState.hoveredOcrBlockId = nil
            aiDecoderState.selectedOcrBlockId = nil
        }
    }

    private func selectIndex(_ index: Int) {
        guard items.indices.contains(index), index != currentIndex else { return }
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            currentIndex = index
            zoomPreset = .fit
            rotationDegrees = 0
            panOffset = .zero
            aiDecoderState.hoveredOcrBlockId = nil
            aiDecoderState.selectedOcrBlockId = nil
        }
    }

    private func stepZoom(_ delta: Int) {
        let next = ReaderImageGalleryEngine.nextZoomPreset(from: zoomPreset, delta: delta)
        zoomPreset = next
        if next == .fit {
            panOffset = .zero
        }
    }

    private func resetViewTransform() {
        zoomPreset = .fit
        rotationDegrees = 0
        panOffset = .zero
    }

    private func rotateClockwise() {
        rotationDegrees = ReaderImageGalleryEngine.nextRotationDegrees(from: rotationDegrees, clockwise: true)
    }

    private func copyCurrentImage() {
        guard let payload = currentPayload, let item = currentItem else { return }
        let pb = NSPasteboard.general
        pb.clearContents()
        let pbItem = NSPasteboardItem()
        if let utType = UTType(mimeType: item.contentType) ?? UTType(filenameExtension: item.fileExtension) {
            pbItem.setData(payload.rawData, forType: NSPasteboard.PasteboardType(utType.identifier))
        }
        if let tiff = payload.image.tiffRepresentation {
            pbItem.setData(tiff, forType: .tiff)
        }
        pb.writeObjects([pbItem])
        feedbackMessage = l("reader_gallery.feedback.copied")
        feedbackIsError = false
    }

    private func saveCurrentImage() {
        guard let payload = currentPayload, let item = currentItem else { return }
        let panel = NSSavePanel()
        panel.title = l("reader_gallery.panel.save_title")
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = item.safeExportName
        if let utType = UTType(filenameExtension: item.fileExtension) {
            panel.allowedContentTypes = [utType]
        }
        guard panel.runModal() == .OK, let destURL = panel.url else { return }
        do {
            try payload.rawData.write(to: destURL, options: .atomic)
            feedbackMessage = lf("reader_gallery.feedback.saved_one", destURL.lastPathComponent)
            feedbackIsError = false
        } catch {
            feedbackMessage = lf("reader_gallery.error.save_failed", error.localizedDescription)
            feedbackIsError = true
        }
    }

    private func saveAllImages() async {
        guard !isSavingAll else { return }
        isSavingAll = true
        defer { isSavingAll = false }
        let safeItems = items.filter { !$0.requiresSafetyConfirmation || confirmedRiskIds.contains($0.id) }
        guard !safeItems.isEmpty else { return }
        await ReaderImageGalleryLoader.saveAllImages(
            items: safeItems,
            accountId: detail.summary.accountId,
            store: store
        ) { msg, isErr in
            feedbackMessage = msg
            feedbackIsError = isErr
        }
    }

    private func loadCurrentAndAdjacentIfSafe() async {
        guard let item = currentItem else { return }
        await loadImage(item, force: false)
        if items.count > 1 {
            let nextIdx = ReaderImageGalleryEngine.wrappedIndex(current: currentIndex, delta: 1, count: items.count)
            let nextItem = items[nextIdx]
            if !nextItem.requiresSafetyConfirmation {
                await loadImage(nextItem, force: false)
            }
        }
    }

    private func loadImage(_ item: ReaderImageItem, force: Bool) async {
        if item.requiresSafetyConfirmation && !confirmedRiskIds.contains(item.id) {
            return
        }
        if !force && payloads[item.id] != nil {
            return
        }
        guard !loadingIds.contains(item.id) else { return }
        loadingIds.insert(item.id)
        errorMessages[item.id] = nil
        defer { loadingIds.remove(item.id) }

        do {
            let payload = try await ReaderImageGalleryLoader.loadImage(
                for: item,
                accountId: detail.summary.accountId,
                store: store,
                allowDemoFallback: true
            )
            payloads[item.id] = payload
        } catch {
            errorMessages[item.id] = lf("reader_gallery.error.load_failed", error.localizedDescription)
        }
    }

    private func l(_ key: String) -> String {
        ReaderImageGalleryL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        String(
            format: ReaderImageGalleryL10n.string(key, localeCode: localeCode),
            locale: Locale(identifier: localeCode),
            arguments: args
        )
    }
}
