import AppKit
import PlumeModels
import PlumeAppCore
import PlumeAttachmentsKit
import SwiftUI
import UniformTypeIdentifiers

package struct ZipArchiveInspectorSheetView: View {
    package let item: IndexedAttachmentItem
    @Bindable package var store: AppStore

    @Environment(\.dismiss) var dismiss
    @Environment(\.plumePalette) var palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @Environment(\.openSettings) var openSettings

    @State private var archiveData: Data?
    @State var report: ZipArchiveInspectionReport?
    @State private var searchQuery = ""
    @State private var activeFilter: ZipEntryFilter = .all
    @State var selectedEntryId: Int?
    @State private var isLoading = true
    @State private var isExtracting = false
    @State private var errorMessage: String?
    @State var feedbackMessage: String?
    @State var feedbackIsError = false

    // AI Bilingual Manifest, Deliverable Audit & Reply Studio state
    @State var showAiDrawer = false
    @State var aiDrawerTab: ZipAiDrawerTab = .audit
    @State var showInlineBilingualPaths = true
    @State var aiTargetLanguage: TranslationTargetLanguage = .en
    @State var aiLanguageInitialized = false
    @State var aiBrief: ZipAiManifestBrief?
    @State var aiTranslation: ZipAiFilenameTranslation?
    @State var isRunningAiBrief = false
    @State var isRunningAiTranslation = false
    @State var aiErrorMessage: String?
    @State var selectedFollowUpEntryIds: Set<Int> = []
    @State var selectedFollowUpCheckIds: Set<String> = []
    @State var showAiReplySheet = false
    @State var aiBriefTask: Task<Void, Never>?
    @State var aiTranslationTask: Task<Void, Never>?

    var localeCode: String { store.effectiveLocaleCode }
    var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode }

    private var filteredEntries: [ZipEntryInfo] {
        guard let report else { return [] }
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return report.entries.filter { entry in
            let matchesFilter: Bool = switch activeFilter {
            case .all: true
            case .risky: !entry.findings.isEmpty
            case .executables: entry.findings.contains(.dangerousExecutable) || entry.findings.contains(.doubleExtensionLure)
            case .nested: entry.findings.contains(.nestedArchive)
            case .folders: entry.isDirectory
            }
            guard matchesFilter else { return false }
            if query.isEmpty { return true }
            return entry.entryPath.lowercased().contains(query) || entry.displayName.lowercased().contains(query)
        }
    }

    private var selectedEntry: ZipEntryInfo? {
        guard let report, let selectedEntryId else { return nil }
        return report.entries.first(where: { $0.id == selectedEntryId })
    }

    private var canExtractSelected: Bool {
        guard let entry = selectedEntry, archiveData != nil, !isExtracting else { return false }
        return entry.canSafelyExtract && entry.uncompressedSize <= ZipArchiveInspectorEngine.defaultMaxExtractBytes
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
                        verdictAndKpiStrip(report)
                        Divider().overlay(palette.borderSubtle)
                        if report.isDemoSample {
                            demoBanner
                            Divider().overlay(palette.borderSubtle)
                        }
                        searchAndFilterBar(report)
                        Divider().overlay(palette.borderSubtle)

                        HStack(alignment: .top, spacing: 0) {
                            entriesColumn.frame(maxWidth: .infinity, maxHeight: .infinity)
                            Rectangle().fill(palette.borderSubtle).frame(width: 1)
                            selectedEntryColumn.frame(width: 286).frame(maxHeight: .infinity)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                    if showAiDrawer {
                        Rectangle().fill(palette.borderSubtle).frame(width: 1)
                        aiManifestDrawerPane(report)
                            .frame(width: 310)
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
        .frame(width: showAiDrawer ? 1060 : 760, height: 560)
        .background(palette.canvasDetail)
        .onExitCommand { dismiss() }
        .task(id: item.id) { await loadAndInspect() }
        .onChange(of: aiTargetLanguage) { _, _ in handleAiTargetLanguageChange() }
        .onChange(of: aiDrawerTab) { _, newTab in handleAiDrawerTabChange(newTab) }
        .onDisappear { cancelAiTasks() }
        .sheet(isPresented: $showAiReplySheet) { aiReplySheetContent }
    }

    // MARK: - Header & Verdict Strip

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentPrimarySoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentPrimary.opacity(palette.isDark ? 0.35 : 0.22), lineWidth: 1)
                Image(systemName: "doc.zipper").font(.system(size: 14, weight: .semibold)).foregroundStyle(palette.accentPrimary)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(l("zip_inspector.sheet.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                    if report?.isDemoSample == true {
                        tagBadge(l("zip_inspector.demo.badge"), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                    }
                }
                Text(l("zip_inspector.sheet.subtitle")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }
            Spacer(minLength: PlumeMetrics.space2)
            aiManifestToggleButton
            PlumeIconButton(
                systemImage: "xmark", size: 26, iconSize: 11,
                helpText: l("zip_inspector.action.close"), accessibilityLabelText: l("zip_inspector.action.close")
            ) { dismiss() }
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasDetail)
    }

    private func verdictAndKpiStrip(_ report: ZipArchiveInspectionReport) -> some View {
        let (fg, bg) = severityColors(report.overallSeverity)
        return VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: PlumeMetrics.space2) {
                HStack(spacing: 5) {
                    Image(systemName: severityIcon(report.overallSeverity)).font(.system(size: 11.5, weight: .semibold))
                    Text(l("zip_inspector.severity.\(report.overallSeverity.rawValue)")).font(.system(size: 11, weight: .semibold))
                }
                .foregroundStyle(fg).padding(.horizontal, 8).padding(.vertical, 3)
                .background(Capsule().fill(bg)).fixedSize(horizontal: true, vertical: false)

                Text(report.filename)
                    .plumeFont(PlumeTypography.callout).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                    .lineLimit(1).truncationMode(.middle)
                if report.isZip64 { tagBadge(l("zip_inspector.badge.zip64"), fg: palette.accentPrimary, bg: palette.accentPrimarySoft) }
                if report.isTruncated { tagBadge(l("zip_inspector.badge.truncated"), fg: palette.accentWarning, bg: palette.accentWarningSoft) }
                Spacer(minLength: PlumeMetrics.space2)
            }

            Text(l("zip_inspector.verdict.\(report.overallSeverity.rawValue)"))
                .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)

            HStack(spacing: PlumeMetrics.space2) {
                kpiPill(label: l("zip_inspector.kpi.entries"), value: lf("zip_inspector.kpi.entries_value", report.entryCount, report.directoryCount))
                kpiPill(label: l("zip_inspector.kpi.compressed"), value: AttachmentSizeFormatter.format(bytes: report.totalCompressedBytes, localeCode: localeCode))
                kpiPill(label: l("zip_inspector.kpi.uncompressed"), value: AttachmentSizeFormatter.format(bytes: report.totalUncompressedBytes, localeCode: localeCode))
                kpiPill(label: l("zip_inspector.kpi.ratio"), value: lf("zip_inspector.kpi.ratio_value", report.overallRatio))
                kpiPill(
                    label: l("zip_inspector.kpi.risks"),
                    value: lf("zip_inspector.kpi.risks_value", report.riskyEntryCount),
                    valueColor: report.riskyEntryCount > 0 ? fg : palette.accentSuccess
                )
            }
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.canvasList)
    }

    private var demoBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "sparkles").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(palette.accentPrimary)
            Text(l("zip_inspector.demo.banner")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            Spacer()
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, 6)
        .background(palette.accentPrimarySoft.opacity(0.65))
    }

    private func searchAndFilterBar(_ report: ZipArchiveInspectionReport) -> some View {
        HStack(spacing: PlumeMetrics.space2) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").font(.system(size: 11.5, weight: .medium)).foregroundStyle(palette.inkTertiary)
                TextField(l("zip_inspector.search.placeholder"), text: $searchQuery)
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
                    ForEach(ZipEntryFilter.allCases) { filter in
                        let isSelected = activeFilter == filter
                        Button { activeFilter = filter } label: {
                            HStack(spacing: 4) {
                                Text(l("zip_inspector.filter.\(filter.rawValue)"))
                                    .plumeFont(PlumeTypography.timestamp).fontWeight(isSelected ? .semibold : .medium)
                                Text("\(filterCount(filter, in: report))")
                                    .font(.system(size: 10, weight: .semibold, design: .monospaced)).opacity(0.8)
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

    // MARK: - Entries & Detail Columns

    private var entriesColumn: some View {
        Group {
            if filteredEntries.isEmpty {
                VStack(spacing: PlumeMetrics.space2) {
                    Spacer()
                    Image(systemName: "tray").font(.system(size: 22)).foregroundStyle(palette.inkTertiary)
                    Text(l("zip_inspector.entries.empty"))
                        .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).multilineTextAlignment(.center)
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity).padding(PlumeMetrics.space4)
            } else {
                ScrollView {
                    LazyVStack(spacing: 6) {
                        ForEach(filteredEntries) { entryRow($0) }
                    }
                    .padding(PlumeMetrics.space3)
                }
            }
        }
        .background(palette.canvasDetail)
    }

    private func entryRow(_ entry: ZipEntryInfo) -> some View {
        let isSelected = selectedEntryId == entry.id
        let (sevColor, sevBg) = severityColors(entry.highestSeverity)
        return Button { selectedEntryId = entry.id } label: {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 7) {
                    Circle().fill(sevColor).frame(width: 7, height: 7)
                    Image(systemName: entryIcon(entry)).font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(entry.findings.isEmpty ? palette.inkSecondary : sevColor)
                    Text(entry.entryPath)
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .foregroundStyle(palette.inkPrimary).lineLimit(1).truncationMode(.middle)
                    Spacer(minLength: 4)
                    if entry.isEncrypted {
                        Image(systemName: "lock.fill").font(.system(size: 10)).foregroundStyle(palette.accentWarning)
                    }
                }
                if showInlineBilingualPaths,
                   let translatedPath = aiTranslation?.translatedPathsByEntryId[entry.id],
                   !translatedPath.isEmpty,
                   translatedPath != entry.entryPath {
                    HStack(spacing: 4) {
                        Image(systemName: "globe")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(palette.accentAi)
                        Text(translatedPath)
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkSecondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    .padding(.leading, 14)
                }
                HStack(spacing: 6) {
                    if entry.isDirectory {
                        tagBadge(l("zip_inspector.entry.directory"), fg: palette.inkSecondary, bg: palette.surfaceCard)
                    } else {
                        tagBadge(entry.compressionMethod.displayName, fg: palette.inkSecondary, bg: palette.surfaceCard)
                        let comp = AttachmentSizeFormatter.format(bytes: entry.compressedSize, localeCode: localeCode)
                        let uncomp = AttachmentSizeFormatter.format(bytes: entry.uncompressedSize, localeCode: localeCode)
                        let ratio = String(format: "%.1f×", locale: Locale(identifier: localeCode), entry.compressionRatio)
                        Text("\(comp) → \(uncomp) · \(ratio)")
                            .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary).monospacedDigit().lineLimit(1)
                    }
                    Spacer(minLength: 2)
                    ForEach(entry.findings.prefix(2)) { kind in
                        let (kFg, kBg) = severityColors(kind.severity(compressionRatio: entry.compressionRatio, uncompressedSize: entry.uncompressedSize))
                        tagBadge(l("zip_inspector.risk.\(kind.rawValue)"), fg: kFg, bg: kBg)
                    }
                    if entry.findings.count > 2 { tagBadge("+\(entry.findings.count - 2)", fg: sevColor, bg: sevBg) }
                }
            }
            .padding(.horizontal, PlumeMetrics.space3).padding(.vertical, 8)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(isSelected ? palette.surfaceSelection : palette.surfaceSubtle))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).strokeBorder(isSelected ? palette.surfaceSelectionBorder : palette.borderSubtle, lineWidth: isSelected ? 1.25 : 1))
        }
        .buttonStyle(.plain)
    }

    private var selectedEntryColumn: some View {
        ScrollView {
            if let entry = selectedEntry {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    Text(l("zip_inspector.detail.section_risks")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkTertiary)
                    if entry.findings.isEmpty {
                        HStack(spacing: 8) {
                            Image(systemName: "checkmark.shield.fill").font(.system(size: 13)).foregroundStyle(palette.accentSuccess)
                            Text(l("zip_inspector.detail.no_risks")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                            Spacer()
                        }
                        .padding(PlumeMetrics.space3)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentSuccessSoft.opacity(0.65)))
                    } else {
                        VStack(spacing: 6) {
                            ForEach(entry.findings) { kind in
                                let (fg, bg) = severityColors(kind.severity(compressionRatio: entry.compressionRatio, uncompressedSize: entry.uncompressedSize))
                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(spacing: 6) {
                                        Circle().fill(fg).frame(width: 6.5, height: 6.5)
                                        Text(l("zip_inspector.risk.\(kind.rawValue)")).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(fg)
                                        Spacer()
                                    }
                                    Text(l("zip_inspector.risk.\(kind.rawValue).detail"))
                                        .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                .padding(PlumeMetrics.space2 + 2)
                                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(bg.opacity(0.55)))
                                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).strokeBorder(fg.opacity(0.25), lineWidth: 1))
                            }
                        }
                    }

                    if let blockMessage = extractionBlockReason(for: entry) {
                        HStack(alignment: .top, spacing: 7) {
                            Image(systemName: "hand.raised.fill").font(.system(size: 11.5)).foregroundStyle(palette.accentWarning).padding(.top, 2)
                            Text(blockMessage).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(PlumeMetrics.space2 + 2)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentWarningSoft.opacity(0.6)))
                    }

                    Text(l("zip_inspector.detail.section_meta")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkTertiary)
                    VStack(spacing: 6) {
                        detailMetaRow(l("zip_inspector.detail.path"), value: entry.entryPath, monospaced: true)
                        detailMetaRow(l("zip_inspector.detail.method"), value: entry.compressionMethod.displayName)
                        if !entry.isDirectory {
                            detailMetaRow(l("zip_inspector.detail.compressed"), value: AttachmentSizeFormatter.format(bytes: entry.compressedSize, localeCode: localeCode), monospaced: true)
                            detailMetaRow(l("zip_inspector.detail.uncompressed"), value: AttachmentSizeFormatter.format(bytes: entry.uncompressedSize, localeCode: localeCode), monospaced: true)
                            detailMetaRow(l("zip_inspector.detail.ratio"), value: String(format: "%.1f×", locale: Locale(identifier: localeCode), entry.compressionRatio), monospaced: true)
                            detailMetaRow(l("zip_inspector.detail.crc32"), value: String(format: "0x%08X", entry.crc32), monospaced: true)
                            if entry.canSafelyExtract {
                                detailMetaRow(l("zip_inspector.detail.sanitized_name"), value: ZipArchiveInspectorEngine.sanitizeLeafFilename(entry.entryPath), monospaced: true)
                            }
                        }
                        if let modDate = entry.modifiedAt {
                            detailMetaRow(l("zip_inspector.detail.modified"), value: modDate.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened, locale: store.effectiveLocale)))
                        }
                    }
                }
                .padding(PlumeMetrics.space4)
            } else {
                VStack(spacing: PlumeMetrics.space2) {
                    Spacer()
                    Image(systemName: "doc.text.magnifyingglass").font(.system(size: 24)).foregroundStyle(palette.inkTertiary)
                    Text(l("zip_inspector.entry.select_prompt")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).multilineTextAlignment(.center)
                    Spacer()
                }
                .frame(maxWidth: .infinity, minHeight: 280).padding(PlumeMetrics.space4)
            }
        }
        .background(palette.canvasList)
    }

    // MARK: - Footer & Helpers

    private var footerBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Button { copyMarkdownReport() } label: {
                HStack(spacing: 5) {
                    Image(systemName: "doc.on.doc").font(.system(size: 11, weight: .semibold))
                    Text(l("zip_inspector.action.copy_report")).plumeFont(PlumeTypography.caption).fontWeight(.medium)
                }
                .foregroundStyle(palette.inkPrimary).padding(.horizontal, PlumeMetrics.space3).padding(.vertical, 6.5)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.surfaceSubtle))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
            .buttonStyle(PlumePressButtonStyle()).focusEffectDisabled().disabled(report == nil)

            Spacer()

            Button { dismiss() } label: {
                Text(l("zip_inspector.action.close")).plumeFont(PlumeTypography.caption).fontWeight(.medium)
                    .foregroundStyle(palette.inkSecondary).padding(.horizontal, PlumeMetrics.space3).padding(.vertical, 6.5)
            }
            .buttonStyle(PlumePressButtonStyle()).focusEffectDisabled()

            Button { extractSelectedEntry() } label: {
                HStack(spacing: 6) {
                    if isExtracting {
                        ProgressView().controlSize(.small).scaleEffect(0.75).frame(width: 12, height: 12)
                    } else {
                        Image(systemName: "shield.checkered").font(.system(size: 11.5, weight: .semibold))
                    }
                    Text(l(isExtracting ? "zip_inspector.action.extracting" : "zip_inspector.action.extract_selected"))
                        .plumeFont(PlumeTypography.caption).fontWeight(.semibold)
                }
                .foregroundStyle(palette.inkOnAccent).padding(.horizontal, PlumeMetrics.space3 + 4).padding(.vertical, 7)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentPrimary))
            }
            .buttonStyle(PlumePressButtonStyle()).focusEffectDisabled().disabled(!canExtractSelected)
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space3).background(palette.canvasDetail)
    }

    private var loadingState: some View {
        VStack(spacing: PlumeMetrics.space3) {
            Spacer(); ProgressView().controlSize(.regular)
            Text(l("zip_inspector.loading")).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary); Spacer()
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
                .foregroundStyle(valueColor ?? palette.inkPrimary).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 9).padding(.vertical, 5.5)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.surfaceSubtle))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func detailMetaRow(_ label: String, value: String, monospaced: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.system(size: 10, weight: .medium)).foregroundStyle(palette.inkTertiary)
            Group {
                if monospaced {
                    Text(value).font(.system(size: 11, weight: .medium, design: .monospaced))
                } else {
                    Text(value).plumeFont(PlumeTypography.caption).fontWeight(.medium)
                }
            }.foregroundStyle(palette.inkPrimary).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, PlumeMetrics.space2 + 2).padding(.vertical, 6)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func tagBadge(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text).font(.system(size: 10, weight: .semibold)).foregroundStyle(fg)
            .padding(.horizontal, 6).padding(.vertical, 2).background(Capsule().fill(bg)).fixedSize(horizontal: true, vertical: false)
    }

    private func filterCount(_ filter: ZipEntryFilter, in report: ZipArchiveInspectionReport) -> Int {
        switch filter {
        case .all: return report.entries.count
        case .risky: return report.entries.filter { !$0.findings.isEmpty }.count
        case .executables: return report.entries.filter { $0.findings.contains(.dangerousExecutable) || $0.findings.contains(.doubleExtensionLure) }.count
        case .nested: return report.entries.filter { $0.findings.contains(.nestedArchive) }.count
        case .folders: return report.entries.filter(\.isDirectory).count
        }
    }

    private func entryIcon(_ entry: ZipEntryInfo) -> String {
        if entry.isDirectory { return "folder.fill" }
        if entry.isEncrypted { return "lock.doc.fill" }
        if entry.highestSeverity == .high { return "exclamationmark.shield.fill" }
        if entry.findings.contains(.nestedArchive) { return "doc.zipper" }
        return "doc"
    }

    private func severityIcon(_ severity: ZipRiskSeverity) -> String {
        switch severity {
        case .safe: return "checkmark.shield.fill"
        case .caution: return "exclamationmark.triangle.fill"
        case .high: return "exclamationmark.shield.fill"
        }
    }

    private func severityColors(_ severity: ZipRiskSeverity) -> (Color, Color) {
        switch severity {
        case .safe: return (palette.accentSuccess, palette.accentSuccessSoft)
        case .caution: return (palette.accentWarning, palette.accentWarningSoft)
        case .high: return (palette.accentDanger, palette.accentDangerSoft)
        }
    }

    private func extractionBlockReason(for entry: ZipEntryInfo) -> String? {
        if entry.isDirectory { return l("zip_inspector.detail.extract_blocked_dir") }
        if entry.isEncrypted { return l("zip_inspector.detail.extract_blocked_encrypted") }
        if entry.findings.contains(.zipSlipPath) || entry.findings.contains(.absolutePath) || entry.findings.contains(.nullByteOrControl) {
            return l("zip_inspector.detail.extract_blocked_unsafe")
        }
        if !entry.compressionMethod.isExtractableSupported {
            return lf("zip_inspector.detail.extract_blocked_method", entry.compressionMethod.displayName)
        }
        if entry.uncompressedSize > ZipArchiveInspectorEngine.defaultMaxExtractBytes {
            return l("zip_inspector.detail.extract_blocked_size")
        }
        return nil
    }

    // MARK: - Actions

    private func loadAndInspect() async {
        if !aiLanguageInitialized {
            aiTargetLanguage = TranslationTargetLanguage.from(code: localeCode)
            aiLanguageInitialized = true
        }
        resetAiStateForReload()
        isLoading = true; errorMessage = nil; feedbackMessage = nil
        var resolvedData: Data?; var resolvedDemo = false

        do {
            let download = try await store.client.downloadAttachment(messageId: item.messageId, partId: item.partId)
            if let decoded = Data(base64Encoded: download.dataBase64, options: .ignoreUnknownCharacters),
               ZipArchiveInspectorEngine.inspect(data: decoded, filename: item.filename) != nil {
                resolvedData = decoded
            }
        } catch {
            if !isDemoActive {
                errorMessage = lf("zip_inspector.error.load_failed", error.localizedDescription); isLoading = false; return
            }
        }

        if resolvedData == nil && isDemoActive {
            resolvedData = ZipArchiveInspectorEngine.makeDemoArchive(); resolvedDemo = true
        }
        guard let data = resolvedData,
              let parsedReport = ZipArchiveInspectorEngine.inspect(data: data, filename: item.filename, isDemoSample: resolvedDemo) else {
            errorMessage = l("zip_inspector.error.invalid_zip"); isLoading = false; return
        }

        archiveData = data; report = parsedReport
        selectedEntryId = parsedReport.entries.first(where: { $0.canSafelyExtract })?.id ?? parsedReport.entries.first?.id
        isLoading = false
    }

    private func extractSelectedEntry() {
        guard let data = archiveData, let entry = selectedEntry else { return }
        isExtracting = true; defer { isExtracting = false }
        do {
            let extracted = try ZipArchiveInspectorEngine.extractSingleEntry(from: data, entry: entry)
            let panel = NSSavePanel()
            panel.title = l("zip_inspector.save_panel.title"); panel.canCreateDirectories = true
            panel.nameFieldStringValue = extracted.sanitizedFilename
            if let ext = extracted.sanitizedFilename.split(separator: ".").last,
               let utType = UTType(filenameExtension: String(ext)) {
                panel.allowedContentTypes = [utType]
            }
            guard panel.runModal() == .OK, let destURL = panel.url else { return }
            do {
                try extracted.data.write(to: destURL, options: .atomic)
                let sizeStr = AttachmentSizeFormatter.format(bytes: UInt64(extracted.data.count), localeCode: localeCode)
                feedbackMessage = lf("zip_inspector.feedback.extracted", destURL.lastPathComponent, sizeStr); feedbackIsError = false
            } catch {
                feedbackMessage = lf("zip_inspector.feedback.save_failed", error.localizedDescription); feedbackIsError = true
            }
        } catch let error as ZipExtractionError {
            feedbackMessage = localizedExtractionError(error); feedbackIsError = true
        } catch {
            feedbackMessage = lf("zip_inspector.feedback.save_failed", error.localizedDescription); feedbackIsError = true
        }
    }

    private func localizedExtractionError(_ error: ZipExtractionError) -> String {
        switch error {
        case .encryptedEntry: return l("zip_inspector.extract_error.encrypted")
        case .unsafePath: return l("zip_inspector.extract_error.unsafe_path")
        case .isDirectory: return l("zip_inspector.extract_error.directory")
        case .unsupportedMethod(let code): return lf("zip_inspector.extract_error.unsupported_method", Int64(code))
        case .sizeLimitExceeded(let actual, let limit):
            return lf("zip_inspector.extract_error.size_limit",
                      AttachmentSizeFormatter.format(bytes: limit, localeCode: localeCode),
                      AttachmentSizeFormatter.format(bytes: actual, localeCode: localeCode))
        case .malformedHeader: return l("zip_inspector.extract_error.malformed")
        case .decompressionFailed: return l("zip_inspector.extract_error.decompression")
        }
    }

    private func copyMarkdownReport() {
        guard let report else { return }
        let markdown = ZipArchiveInspectorEngine.exportMarkdownReport(report: report, localeCode: localeCode)
        NSPasteboard.general.clearContents(); NSPasteboard.general.setString(markdown, forType: .string)
        feedbackMessage = l("zip_inspector.feedback.copied_report"); feedbackIsError = false
    }

    private func l(_ key: String) -> String { ZipArchiveInspectorL10n.string(key, localeCode: localeCode) }
    private func lf(_ key: String, _ args: CVarArg...) -> String {
        String(format: ZipArchiveInspectorL10n.string(key, localeCode: localeCode), locale: Locale(identifier: localeCode), arguments: args)
    }
}
