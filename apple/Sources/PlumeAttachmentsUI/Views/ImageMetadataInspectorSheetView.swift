import AppKit
import PlumeModels
import PlumeAppCore
import PlumeAttachmentsKit
import SwiftUI
import UniformTypeIdentifiers

package struct ImageMetadataInspectorSheetView: View {
    private enum WorkspaceTab: String, CaseIterable, Identifiable {
        case metadata, scrub
        var id: String { rawValue }
    }

    package let item: IndexedAttachmentItem
    @Bindable package var store: AppStore

    @Environment(\.dismiss) var dismiss
    @Environment(\.plumePalette) var palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @Environment(\.openWindow) var openWindow
    @Environment(\.openSettings) var openSettings

    @State private var originalAttachmentData: Data?
    @State var activeData: Data?
    @State var activeFilename = ""
    @State var report: ImageMetadataInspectionReport?
    @State var scrubOptions = ImageMetadataScrubOptions()
    @State var scrubResult: ImageMetadataScrubResult?

    @State private var activeTab: WorkspaceTab = .metadata
    @State private var searchQuery = ""
    @State private var activeFilter: ImageMetadataFilter = .all
    @State private var isLoading = true
    @State private var isScrubbing = false
    @State private var errorMessage: String?
    @State var feedbackMessage: String?
    @State var feedbackIsError = false

    // AI EXIF Privacy Auditor, Bilingual Tag Translator & Clearance Studio state
    @State var showAiDrawer = false
    @State var aiDrawerTab: ImageExifAiDrawerTab = .audit
    @State var aiTargetLanguage: TranslationTargetLanguage = .zhHans
    @State var aiLanguageInitialized = false
    @State var aiAuditReport: ImageExifAiAuditReport?
    @State var aiBilingualTags: ImageExifBilingualTagResult?
    @State var isRunningAiAudit = false
    @State var isRunningAiTags = false
    @State var aiErrorMessage: String?
    @State var previousScrubOptions: ImageMetadataScrubOptions?
    @State var showAiClearanceSheet = false
    @State var aiAuditTask: Task<Void, Never>?
    @State var aiTagsTask: Task<Void, Never>?

    var localeCode: String { store.effectiveLocaleCode }
    var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode }
    private var thumbnailImage: NSImage? { activeData.flatMap { NSImage(data: $0) } }

    private var filteredEntries: [ImageMetadataEntry] {
        guard let report else { return [] }
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return report.entries.filter { entry in
            let matchesFilter: Bool = switch activeFilter {
            case .all: true
            case .sensitive: entry.isSensitive
            case .locationGps, .cameraLens, .captureSoftware, .iptcXmp, .technicalColor:
                entry.category == activeFilter.category
            }
            guard matchesFilter else { return false }
            if query.isEmpty { return true }
            return entry.key.lowercased().contains(query)
                || entry.rawKey.lowercased().contains(query)
                || entry.value.lowercased().contains(query)
        }
    }

    private var groupedFilteredEntries: [(ImageMetadataCategory, [ImageMetadataEntry])] {
        let grouped = Dictionary(grouping: filteredEntries, by: \.category)
        return ImageMetadataCategory.allCases.compactMap { category in
            guard let items = grouped[category], !items.isEmpty else { return nil }
            return (category, items)
        }
    }

    private var projectedRemovalCount: Int {
        guard let report else { return 0 }
        return report.entries.filter { $0.isRemovedBy(options: scrubOptions) }.count
    }


    package init(
        item: IndexedAttachmentItem,
        store: AppStore
    ) {
        self.item = item
        self.store = store
    }
    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)

            if isLoading {
                loadingState
            } else if let errorMessage {
                errorState(errorMessage)
            } else if let report {
                HStack(spacing: 0) {
                    VStack(spacing: 0) {
                        verdictAndKpiHeader(report)
                        Divider().overlay(palette.borderSubtle)
                        if isDemoActive {
                            demoBanner(report)
                            Divider().overlay(palette.borderSubtle)
                        }
                        tabBody(report)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                    if showAiDrawer {
                        Rectangle().fill(palette.borderSubtle).frame(width: 1)
                        aiAuditorDrawerPane(report)
                            .frame(width: 320)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            if let feedbackMessage {
                Divider().overlay(palette.borderSubtle)
                feedbackBar(feedbackMessage, isError: feedbackIsError)
            }
            Divider().overlay(palette.borderSubtle)
            footerBar
        }
        .frame(width: showAiDrawer ? 1080 : 760, height: 560)
        .background(palette.canvasDetail)
        .onExitCommand { dismiss() }
        .onChange(of: scrubOptions) { _, _ in scrubResult = nil }
        .onChange(of: aiTargetLanguage) { _, _ in handleAiTargetLanguageChange() }
        .onChange(of: aiDrawerTab) { _, newTab in handleAiDrawerTabChange(newTab) }
        .onChange(of: scrubResult) { _, _ in handleScrubResultChange() }
        .onDisappear { cancelAiTasks() }
        .sheet(isPresented: $showAiClearanceSheet) { aiClearanceSheetContent }
        .task(id: item.id) { await loadAndInspect() }
    }

    // MARK: - Header & Verdict Banner

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentPrimarySoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentPrimary.opacity(palette.isDark ? 0.35 : 0.22), lineWidth: 1)
                Image(systemName: "camera.metering.center.weighted")
                    .font(.system(size: 14, weight: .semibold)).foregroundStyle(palette.accentPrimary)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(l("image_inspector.sheet.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                    if report?.isDemoSample == true {
                        tagBadge(l("image_inspector.demo.badge"), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                    }
                }
                Text(l("image_inspector.sheet.subtitle"))
                    .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)
            aiAuditorToggleButton
            segmentedTabSwitcher
            PlumeIconButton(
                systemImage: "xmark", size: 26, iconSize: 11,
                helpText: l("image_inspector.action.close"), accessibilityLabelText: l("image_inspector.action.close")
            ) { dismiss() }
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasDetail)
    }

    private var segmentedTabSwitcher: some View {
        HStack(spacing: 3) {
            ForEach(WorkspaceTab.allCases) { tab in
                let isSelected = activeTab == tab
                Button { activeTab = tab } label: {
                    Text(l("image_inspector.tab.\(tab.rawValue)"))
                        .plumeFont(PlumeTypography.caption).fontWeight(isSelected ? .semibold : .medium)
                        .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkSecondary)
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(isSelected ? palette.accentPrimarySoft : Color.clear))
                }.buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).fill(palette.surfaceSubtle))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func verdictAndKpiHeader(_ report: ImageMetadataInspectionReport) -> some View {
        let (fg, bg) = riskColors(report.riskLevel)
        return VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: PlumeMetrics.space3) {
                thumbnailPreview.frame(width: 56, height: 44)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: PlumeMetrics.space2) {
                        HStack(spacing: 5) {
                            Image(systemName: riskIcon(report.riskLevel)).font(.system(size: 11, weight: .semibold))
                            Text(l("image_inspector.risk.\(report.riskLevel.rawValue)")).font(.system(size: 11, weight: .semibold))
                        }
                        .foregroundStyle(fg).padding(.horizontal, 8).padding(.vertical, 2.5)
                        .background(Capsule().fill(bg)).fixedSize(horizontal: true, vertical: false)

                        Text(report.filename)
                            .plumeFont(PlumeTypography.callout).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                            .lineLimit(1).truncationMode(.middle)
                    }
                    Text(l("image_inspector.verdict.\(report.riskLevel.rawValue)"))
                        .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
                }
                Spacer(minLength: PlumeMetrics.space2)
            }

            HStack(spacing: PlumeMetrics.space2) {
                kpiPill(label: l("image_inspector.kpi.dimensions"), value: report.dimensionsSummary)
                kpiPill(label: l("image_inspector.kpi.size"), value: AttachmentSizeFormatter.format(bytes: UInt64(max(0, report.byteSize)), localeCode: localeCode))
                kpiPill(label: l("image_inspector.kpi.format"), value: report.formatDisplayName)
                kpiPill(label: l("image_inspector.kpi.sensitive"), value: "\(report.sensitiveCount)", valueColor: report.sensitiveCount > 0 ? fg : palette.accentSuccess)
                kpiPill(
                    label: l("image_inspector.kpi.gps"),
                    value: report.gpsDecimalSummary ?? l("image_inspector.kpi.gps_none"),
                    valueColor: report.gpsDecimalSummary != nil ? palette.accentDanger : palette.accentSuccess
                )
            }
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.canvasList)
    }

    private var thumbnailPreview: some View {
        ZStack {
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.surfaceSubtle)
            if let thumbnailImage {
                Image(nsImage: thumbnailImage).resizable().scaledToFill().frame(width: 56, height: 44).clipped()
            } else {
                Image(systemName: "photo").font(.system(size: 16, weight: .medium)).foregroundStyle(palette.inkTertiary)
            }
        }
        .clipShape(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func demoBanner(_ report: ImageMetadataInspectionReport) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "sparkles").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(palette.accentPrimary)
            Text(l(report.isDemoSample ? "image_inspector.demo.banner_sample" : "image_inspector.demo.banner"))
                .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            Spacer(minLength: 8)
            if report.isDemoSample, originalAttachmentData != nil {
                demoToggleButton(l("image_inspector.demo.restore_attachment")) { restoreOriginalAttachment() }
            } else if !report.isDemoSample {
                demoToggleButton(l("image_inspector.demo.load_sample")) { loadBuiltInDemoSample() }
            }
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, 6)
        .background(palette.accentPrimarySoft.opacity(0.65))
    }

    private func demoToggleButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.accentPrimary)
                .padding(.horizontal, 9).padding(.vertical, 3.5)
                .background(Capsule().fill(palette.surfaceSubtle))
                .overlay(Capsule().strokeBorder(palette.accentPrimary.opacity(0.35), lineWidth: 1))
        }.buttonStyle(.plain)
    }

    // MARK: - Tab Body

    @ViewBuilder
    private func tabBody(_ report: ImageMetadataInspectionReport) -> some View {
        switch activeTab {
        case .metadata: metadataTab(report)
        case .scrub: scrubTab(report)
        }
    }

    private func metadataTab(_ report: ImageMetadataInspectionReport) -> some View {
        VStack(spacing: 0) {
            searchAndFilterBar(report)
            Divider().overlay(palette.borderSubtle)

            if groupedFilteredEntries.isEmpty {
                VStack(spacing: PlumeMetrics.space2) {
                    Spacer()
                    Image(systemName: "magnifyingglass").font(.system(size: 22)).foregroundStyle(palette.inkTertiary)
                    Text(l("image_inspector.entries.empty")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                    Spacer()
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                        ForEach(groupedFilteredEntries, id: \.0) { category, entries in
                            VStack(alignment: .leading, spacing: 6) {
                                HStack(spacing: 6) {
                                    Text(l("image_inspector.category.\(category.rawValue)")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkTertiary)
                                    Text("\(entries.count)").font(.system(size: 10, weight: .semibold, design: .monospaced))
                                        .foregroundStyle(palette.inkSecondary).padding(.horizontal, 6).padding(.vertical, 1.5)
                                        .background(Capsule().fill(palette.surfaceSubtle))
                                    Spacer()
                                }
                                ForEach(entries) { entryRow($0) }
                            }
                        }
                    }.padding(PlumeMetrics.space4)
                }
            }
        }
        .background(palette.canvasDetail)
    }

    private func searchAndFilterBar(_ report: ImageMetadataInspectionReport) -> some View {
        HStack(spacing: PlumeMetrics.space2) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").font(.system(size: 11.5, weight: .medium)).foregroundStyle(palette.inkTertiary)
                TextField(l("image_inspector.search.placeholder"), text: $searchQuery)
                    .textFieldStyle(.plain).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary)
                if !searchQuery.isEmpty {
                    Button { searchQuery = "" } label: {
                        Image(systemName: "xmark.circle.fill").font(.system(size: 11)).foregroundStyle(palette.inkTertiary)
                    }.buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 9).padding(.vertical, 5.5).frame(width: 220)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.surfaceSubtle))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).strokeBorder(palette.borderSubtle, lineWidth: 1))

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(ImageMetadataFilter.allCases) { filter in
                        let isSelected = activeFilter == filter
                        Button { activeFilter = filter } label: {
                            HStack(spacing: 4) {
                                Text(l("image_inspector.filter.\(filter.rawValue)")).plumeFont(PlumeTypography.timestamp).fontWeight(isSelected ? .semibold : .medium)
                                Text("\(filterCount(filter, in: report))").font(.system(size: 10, weight: .semibold, design: .monospaced)).opacity(0.8)
                            }
                            .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkSecondary)
                            .padding(.horizontal, 9).padding(.vertical, 4.5)
                            .background(Capsule().fill(isSelected ? palette.accentPrimarySoft : palette.surfaceSubtle))
                            .overlay(Capsule().strokeBorder(isSelected ? palette.accentPrimary.opacity(0.35) : palette.borderSubtle, lineWidth: 1))
                        }.buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space2)
        .background(palette.canvasDetail)
    }

    private func entryRow(_ entry: ImageMetadataEntry) -> some View {
        let dotColor = entry.isSensitive
            ? (entry.category == .locationGps || entry.rawKey.contains("Serial") ? palette.accentDanger : palette.accentWarning)
            : palette.inkTertiary

        return HStack(alignment: .top, spacing: PlumeMetrics.space2) {
            Circle().fill(dotColor).frame(width: 7, height: 7).padding(.top, 5)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(entry.key).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                    Text(entry.rawKey).font(.system(size: 10, weight: .medium, design: .monospaced)).foregroundStyle(palette.inkTertiary)
                    if entry.isSensitive {
                        tagBadge(
                            l(entry.isRemovedBy(options: scrubOptions) ? "image_inspector.badge.will_strip" : "image_inspector.badge.sensitive"),
                            fg: dotColor, bg: dotColor.opacity(0.14)
                        )
                    }
                }
                Text(entry.value).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                    .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 6)
            Button {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(entry.value, forType: .string)
                feedbackMessage = lf("image_inspector.feedback.copied_value", entry.key); feedbackIsError = false
            } label: {
                Image(systemName: "doc.on.doc").font(.system(size: 11, weight: .medium)).foregroundStyle(palette.inkTertiary).frame(width: 24, height: 24)
            }.buttonStyle(.plain).help(l("image_inspector.action.copy_value"))
        }
        .padding(.horizontal, PlumeMetrics.space3).padding(.vertical, 7)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.surfaceSubtle))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Scrub & Export Tab

    private func scrubTab(_ report: ImageMetadataInspectionReport) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                HStack {
                    Text(l("image_inspector.scrub.policy_header")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkTertiary)
                    Spacer()
                    tagBadge(
                        scrubOptions.hasAnyStripEnabled
                            ? lf("image_inspector.scrub.projected_remove", projectedRemovalCount)
                            : l("image_inspector.scrub.none_selected"),
                        fg: scrubOptions.hasAnyStripEnabled ? palette.accentPrimary : palette.accentWarning,
                        bg: scrubOptions.hasAnyStripEnabled ? palette.accentPrimarySoft : palette.accentWarningSoft
                    )
                }

                VStack(alignment: .leading, spacing: 10) {
                    policyToggle(isOn: $scrubOptions.stripGps, title: l("image_inspector.toggle.gps"), detail: l("image_inspector.toggle.gps_detail"))
                    policyToggle(isOn: $scrubOptions.stripCameraAndSerial, title: l("image_inspector.toggle.camera"), detail: l("image_inspector.toggle.camera_detail"))
                    policyToggle(isOn: $scrubOptions.stripTimestamps, title: l("image_inspector.toggle.timestamps"), detail: l("image_inspector.toggle.timestamps_detail"))
                    policyToggle(isOn: $scrubOptions.stripIptcAndXmp, title: l("image_inspector.toggle.iptc_xmp"), detail: l("image_inspector.toggle.iptc_xmp_detail"))
                    policyToggle(isOn: $scrubOptions.preserveOrientation, title: l("image_inspector.toggle.orientation"), detail: l("image_inspector.toggle.orientation_detail"))
                }
                .padding(PlumeMetrics.space3)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).fill(palette.surfaceSubtle))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).strokeBorder(palette.borderSubtle, lineWidth: 1))

                if report.isLossySource {
                    HStack(spacing: PlumeMetrics.space3) {
                        Text(l("image_inspector.scrub.quality")).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                        Slider(value: $scrubOptions.outputQuality, in: 0.50...1.0, step: 0.02)
                        Text("\(Int((scrubOptions.outputQuality * 100).rounded()))%")
                            .font(.system(size: 12, weight: .semibold, design: .monospaced)).foregroundStyle(palette.inkSecondary).frame(width: 44, alignment: .trailing)
                    }
                    .padding(PlumeMetrics.space3)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).fill(palette.surfaceSubtle))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).strokeBorder(palette.borderSubtle, lineWidth: 1))
                } else {
                    HStack(spacing: 8) {
                        Image(systemName: "checkerboard.rectangle").font(.system(size: 12)).foregroundStyle(palette.accentPrimary)
                        Text(l("image_inspector.scrub.png_lossless")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                    }
                    .padding(PlumeMetrics.space3).frame(maxWidth: .infinity, alignment: .leading)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).fill(palette.surfaceSubtle))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).strokeBorder(palette.borderSubtle, lineWidth: 1))
                }

                if let result = scrubResult {
                    comparisonBanner(result)
                } else {
                    Button { feedbackMessage = nil; _ = performScrub() } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "checkmark.shield").font(.system(size: 11.5, weight: .semibold))
                            Text(l("image_inspector.action.run_scrub")).plumeFont(PlumeTypography.caption).fontWeight(.semibold)
                        }
                        .frame(maxWidth: .infinity).foregroundStyle(palette.inkPrimary).padding(.vertical, 8)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.surfaceSubtle))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).strokeBorder(palette.borderSubtle, lineWidth: 1))
                    }.buttonStyle(PlumePressButtonStyle()).focusEffectDisabled().disabled(activeData == nil || isScrubbing)
                }
            }.padding(PlumeMetrics.space4)
        }.background(palette.canvasDetail)
    }

    private func policyToggle(isOn: Binding<Bool>, title: String, detail: String) -> some View {
        Toggle(isOn: isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                Text(detail).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
            }
        }.toggleStyle(.checkbox)
    }

    private func comparisonBanner(_ result: ImageMetadataScrubResult) -> some View {
        let (fg, bg) = riskColors(result.after.riskLevel)
        let beforeSize = AttachmentSizeFormatter.format(bytes: UInt64(max(0, result.before.byteSize)), localeCode: localeCode)
        let afterSize = AttachmentSizeFormatter.format(bytes: UInt64(max(0, result.after.byteSize)), localeCode: localeCode)
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: "checkmark.seal.fill").font(.system(size: 13)).foregroundStyle(palette.accentSuccess)
                Text(l("image_inspector.result.title")).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                Spacer()
                tagBadge(l("image_inspector.risk.\(result.after.riskLevel.rawValue)"), fg: fg, bg: bg)
            }
            HStack(spacing: PlumeMetrics.space2) {
                tagBadge(lf("image_inspector.result.removed", result.removedTagCount), fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
                tagBadge(lf("image_inspector.result.remaining", result.after.sensitiveCount), fg: fg, bg: bg)
                tagBadge(lf("image_inspector.result.size_delta", beforeSize, afterSize), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
            }
        }
        .padding(PlumeMetrics.space3)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).fill(palette.accentSuccessSoft.opacity(palette.isDark ? 0.35 : 0.6)))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).strokeBorder(palette.accentSuccess.opacity(0.25), lineWidth: 1))
    }

    // MARK: - Footer & Helpers

    private var footerBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Button { copyMarkdownReport() } label: {
                HStack(spacing: 5) {
                    Image(systemName: "doc.on.doc").font(.system(size: 11, weight: .semibold))
                    Text(l("image_inspector.action.copy_report")).plumeFont(PlumeTypography.caption).fontWeight(.medium)
                }
                .foregroundStyle(palette.inkPrimary).padding(.horizontal, PlumeMetrics.space3).padding(.vertical, 6.5)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.surfaceSubtle))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }.buttonStyle(PlumePressButtonStyle()).focusEffectDisabled().disabled(report == nil)

            Spacer()

            Button { copyCleanImage() } label: {
                HStack(spacing: 5) {
                    Image(systemName: "photo.on.rectangle").font(.system(size: 11, weight: .semibold))
                    Text(l("image_inspector.action.copy_clean_image")).plumeFont(PlumeTypography.caption).fontWeight(.medium)
                }
                .foregroundStyle(palette.inkPrimary).padding(.horizontal, PlumeMetrics.space3).padding(.vertical, 6.5)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.surfaceSubtle))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }.buttonStyle(PlumePressButtonStyle()).focusEffectDisabled().disabled(activeData == nil || isScrubbing)

            Button { saveCleanCopy() } label: {
                HStack(spacing: 6) {
                    if isScrubbing {
                        ProgressView().controlSize(.small).scaleEffect(0.75).frame(width: 12, height: 12)
                    } else {
                        Image(systemName: "lock.shield").font(.system(size: 11.5, weight: .semibold))
                    }
                    Text(l(isScrubbing ? "image_inspector.action.scrubbing" : "image_inspector.action.save_clean_copy"))
                        .plumeFont(PlumeTypography.caption).fontWeight(.semibold)
                }
                .foregroundStyle(palette.inkOnAccent).padding(.horizontal, PlumeMetrics.space3 + 4).padding(.vertical, 7)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentPrimary))
            }.buttonStyle(PlumePressButtonStyle()).focusEffectDisabled().disabled(activeData == nil || isScrubbing)
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space3).background(palette.canvasDetail)
    }

    private var loadingState: some View {
        VStack(spacing: PlumeMetrics.space3) {
            Spacer(); ProgressView().controlSize(.regular)
            Text(l("image_inspector.loading")).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary); Spacer()
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func errorState(_ message: String) -> some View {
        VStack(spacing: PlumeMetrics.space3) {
            Spacer(); Image(systemName: "exclamationmark.triangle").font(.system(size: 28, weight: .medium)).foregroundStyle(palette.accentWarning)
            Text(message).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary).multilineTextAlignment(.center).frame(maxWidth: 420); Spacer()
        }.frame(maxWidth: .infinity, maxHeight: .infinity).padding(PlumeMetrics.space5)
    }

    private func feedbackBar(_ message: String, isError: Bool) -> some View {
        HStack(spacing: 6) {
            Image(systemName: isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .font(.system(size: 11.5)).foregroundStyle(isError ? palette.accentDanger : palette.accentSuccess)
            Text(message).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary).lineLimit(1); Spacer()
            Button { feedbackMessage = nil } label: {
                Image(systemName: "xmark").font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.inkTertiary)
            }.buttonStyle(.plain)
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, 6)
        .background(isError ? palette.accentDangerSoft : palette.accentSuccessSoft)
    }

    private func kpiPill(label: String, value: String, valueColor: Color? = nil) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.system(size: 10, weight: .medium)).foregroundStyle(palette.inkTertiary).lineLimit(1)
            Text(value).font(.system(size: 11.5, weight: .semibold, design: .rounded)).monospacedDigit()
                .foregroundStyle(valueColor ?? palette.inkPrimary).lineLimit(1).truncationMode(.middle)
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 9).padding(.vertical, 5.5)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.surfaceSubtle))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func tagBadge(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text).font(.system(size: 10, weight: .semibold)).foregroundStyle(fg)
            .padding(.horizontal, 6).padding(.vertical, 2).background(Capsule().fill(bg)).fixedSize(horizontal: true, vertical: false)
    }

    private func filterCount(_ filter: ImageMetadataFilter, in report: ImageMetadataInspectionReport) -> Int {
        switch filter {
        case .all: return report.entries.count
        case .sensitive: return report.entries.filter(\.isSensitive).count
        case .locationGps, .cameraLens, .captureSoftware, .iptcXmp, .technicalColor:
            return report.entries.filter { $0.category == filter.category }.count
        }
    }

    private func riskIcon(_ level: ImageMetadataRiskLevel) -> String {
        switch level {
        case .clean: return "checkmark.shield.fill"
        case .caution: return "exclamationmark.triangle.fill"
        case .high: return "exclamationmark.shield.fill"
        }
    }

    private func riskColors(_ level: ImageMetadataRiskLevel) -> (Color, Color) {
        switch level {
        case .clean: return (palette.accentSuccess, palette.accentSuccessSoft)
        case .caution: return (palette.accentWarning, palette.accentWarningSoft)
        case .high: return (palette.accentDanger, palette.accentDangerSoft)
        }
    }

    // MARK: - Actions

    private func loadAndInspect() async {
        resetAiStateForReload()
        if !aiLanguageInitialized {
            aiTargetLanguage = TranslationTargetLanguage.from(code: localeCode)
            aiLanguageInitialized = true
        }
        isLoading = true; errorMessage = nil; scrubResult = nil; feedbackMessage = nil
        var resolvedData: Data?; var resolvedDemo = false

        do {
            let download = try await store.client.downloadAttachment(messageId: item.messageId, partId: item.partId)
            if let decoded = Data(base64Encoded: download.dataBase64, options: .ignoreUnknownCharacters),
               ImageMetadataInspectorEngine.inspect(data: decoded, filename: item.filename) != nil {
                resolvedData = decoded; originalAttachmentData = decoded
            }
        } catch {
            if !isDemoActive {
                errorMessage = lf("image_inspector.error.load_failed", error.localizedDescription); isLoading = false; return
            }
        }

        if resolvedData == nil && isDemoActive {
            resolvedData = ImageMetadataInspectorEngine.makeDemoPhotoWithMetadata(); resolvedDemo = true
        }
        let targetFilename = resolvedDemo ? "SF-Bridge-Site-Photo.jpg" : item.filename
        guard let data = resolvedData,
              let parsed = ImageMetadataInspectorEngine.inspect(data: data, filename: targetFilename, isDemoSample: resolvedDemo) else {
            errorMessage = l("image_inspector.error.invalid_image"); isLoading = false; return
        }
        activeData = data; activeFilename = targetFilename; report = parsed; isLoading = false
    }

    private func loadBuiltInDemoSample() {
        let sample = ImageMetadataInspectorEngine.makeDemoPhotoWithMetadata()
        guard let parsed = ImageMetadataInspectorEngine.inspect(data: sample, filename: "SF-Bridge-Site-Photo.jpg", isDemoSample: true) else { return }
        resetAiStateForReload()
        activeData = sample; activeFilename = "SF-Bridge-Site-Photo.jpg"; report = parsed; scrubResult = nil; feedbackMessage = nil
    }

    private func restoreOriginalAttachment() {
        guard let orig = originalAttachmentData,
              let parsed = ImageMetadataInspectorEngine.inspect(data: orig, filename: item.filename, isDemoSample: false) else { return }
        resetAiStateForReload()
        activeData = orig; activeFilename = item.filename; report = parsed; scrubResult = nil; feedbackMessage = nil
    }

    func performScrub() -> ImageMetadataScrubResult? {
        guard let data = activeData, let report else { return nil }
        isScrubbing = true; defer { isScrubbing = false }
        let mime = report.isDemoSample ? "image/jpeg" : item.contentType
        guard let result = ImageMetadataInspectorEngine.scrub(
            data: data, filename: activeFilename, contentType: mime, options: scrubOptions, isDemoSample: report.isDemoSample
        ) else {
            feedbackMessage = l("image_inspector.error.scrub_failed"); feedbackIsError = true; return nil
        }
        scrubResult = result; return result
    }

    private func copyCleanImage() {
        guard let result = scrubResult ?? performScrub() else { return }
        let pb = NSPasteboard.general; pb.clearContents()
        let pbItem = NSPasteboardItem()
        if let utType = UTType(mimeType: result.contentType) ?? UTType(filenameExtension: (result.suggestedFilename as NSString).pathExtension) {
            pbItem.setData(result.data, forType: NSPasteboard.PasteboardType(utType.identifier))
        }
        if let nsImg = NSImage(data: result.data), let tiff = nsImg.tiffRepresentation { pbItem.setData(tiff, forType: .tiff) }
        pb.writeObjects([pbItem])
        feedbackMessage = lf("image_inspector.feedback.copied_image", result.removedTagCount); feedbackIsError = false
    }

    private func saveCleanCopy() {
        guard let result = scrubResult ?? performScrub() else { return }
        let panel = NSSavePanel()
        panel.title = l("image_inspector.save_panel.title"); panel.canCreateDirectories = true
        panel.nameFieldStringValue = result.suggestedFilename
        if let utType = UTType(filenameExtension: (result.suggestedFilename as NSString).pathExtension) {
            panel.allowedContentTypes = [utType]
        }
        guard panel.runModal() == .OK, let destURL = panel.url else { return }
        do {
            try result.data.write(to: destURL, options: .atomic)
            feedbackMessage = lf("image_inspector.feedback.saved", destURL.lastPathComponent); feedbackIsError = false
        } catch {
            feedbackMessage = lf("image_inspector.error.save_failed", error.localizedDescription); feedbackIsError = true
        }
    }

    private func copyMarkdownReport() {
        guard let report else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(ImageMetadataInspectorEngine.renderMarkdownReport(report, localeCode: localeCode), forType: .string)
        feedbackMessage = l("image_inspector.feedback.copied_report"); feedbackIsError = false
    }

    private func l(_ key: String) -> String { ImageMetadataInspectorL10n.string(key, localeCode: localeCode) }
    private func lf(_ key: String, _ args: CVarArg...) -> String {
        String(format: ImageMetadataInspectorL10n.string(key, localeCode: localeCode), locale: Locale(identifier: localeCode), arguments: args)
    }
}
