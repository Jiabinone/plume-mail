import AppKit
import PlumeModels
import PlumeAppCore
import PlumeAttachmentsKit
import SwiftUI
import UniformTypeIdentifiers

package struct NestedEmlViewerSheetView: View {
    package let item: IndexedAttachmentItem
    @Bindable package var store: AppStore

    @Environment(\.dismiss) var dismiss
    @Environment(\.plumePalette) var palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @Environment(\.openSettings) var openSettings

    struct InspectionFrame: Identifiable {
        let id = UUID()
        let rawData: Data
        let inspection: NestedEmlInspection
    }

    @State var stack: [InspectionFrame] = []
    @State private var activeTab: NestedEmlViewTab = .preview
    @State private var headerSearchQuery = ""
    @State private var securityHeadersOnly = false
    @State private var rawSearchQuery = ""
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State var feedbackMessage: String?
    @State var feedbackIsError = false

    // AI Bilingual Decoder & Escalation Studio state
    @State var showAiDrawer = false
    @State var aiDrawerTab: NestedEmlAiDrawerTab = .brief
    @State var aiBilingualMode: NestedEmlBilingualDisplayMode = .interleaved
    @State var aiTargetLanguage: TranslationTargetLanguage = .en
    @State var aiLanguageInitialized = false
    @State var aiBrief: NestedEmlAiForensicBrief?
    @State var aiBriefFromCache = false
    @State var aiTranslation: NestedEmlBilingualTranslation?
    @State var aiTranslationFromCache = false
    @State var isRunningAiBrief = false
    @State var isRunningAiTranslation = false
    @State var aiErrorMessage: String?
    @State var selectedFactIds: Set<String> = []
    @State var showAiEscalationSheet = false
    @State var aiBriefTask: Task<Void, Never>?
    @State var aiTranslationTask: Task<Void, Never>?

    var localeCode: String { store.effectiveLocaleCode }
    var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode }
    private var currentFrame: InspectionFrame? { stack.last }
    var currentInspection: NestedEmlInspection? { currentFrame?.inspection }

    private var filteredHeaders: [NestedEmlHeaderEntry] {
        guard let headers = currentInspection?.headers else { return [] }
        let query = headerSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return headers.filter { entry in
            if securityHeadersOnly && !entry.isSecurityRelevant { return false }
            guard !query.isEmpty else { return true }
            return entry.name.lowercased().contains(query) || entry.value.lowercased().contains(query)
        }
    }

    private var filteredRawLines: [String] {
        guard let rawSource = currentInspection?.message.rawSource else { return [] }
        let lines = rawSource.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        let query = rawSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return lines }
        return lines.filter { $0.localizedCaseInsensitiveContains(query) }
    }


    package init(item: IndexedAttachmentItem, store: AppStore) {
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
            } else if let inspection = currentInspection {
                HStack(spacing: 0) {
                    VStack(spacing: 0) {
                        if inspection.isDemoSample {
                            demoBanner
                            Divider().overlay(palette.borderSubtle)
                        }
                        messageMetadataCard(inspection)
                        Divider().overlay(palette.borderSubtle)
                        securityTelemetryStrip(inspection.security)
                        Divider().overlay(palette.borderSubtle)
                        tabSwitcherBar(inspection)
                        Divider().overlay(palette.borderSubtle)

                        Group {
                            switch activeTab {
                            case .preview: previewTab(inspection)
                            case .headers: headersTab
                            case .attachments: attachmentsTab(inspection)
                            case .rawSource: rawSourceTab
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                    if showAiDrawer {
                        Rectangle().fill(palette.borderSubtle).frame(width: 1)
                        aiDecoderDrawerPane(inspection)
                            .frame(width: 348)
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
        .frame(width: showAiDrawer ? 1140 : 820, height: 600)
        .background(palette.canvasDetail)
        .onExitCommand { dismiss() }
        .task(id: item.id) { await loadInitial() }
        .onChange(of: aiTargetLanguage) { _, _ in handleAiTargetLanguageChange() }
        .onChange(of: aiDrawerTab) { _, newTab in handleAiDrawerTabChange(newTab) }
        .onDisappear { cancelAiTasks() }
        .sheet(isPresented: $showAiEscalationSheet) { aiEscalationSheetContent }
    }

    // MARK: - Top Header & Metadata

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            if stack.count > 1 {
                Button { popNestedFrame() } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left").font(.system(size: 11, weight: .semibold))
                        Text(l("nested_eml.action.back")).plumeFont(PlumeTypography.caption).fontWeight(.medium)
                    }
                    .foregroundStyle(palette.accentPrimary)
                    .padding(.horizontal, 9).padding(.vertical, 5)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentPrimarySoft))
                }
                .buttonStyle(PlumePressButtonStyle()).focusEffectDisabled()
            }

            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentPrimarySoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentPrimary.opacity(palette.isDark ? 0.35 : 0.22), lineWidth: 1)
                Image(systemName: "envelope.open.fill").font(.system(size: 13.5, weight: .semibold)).foregroundStyle(palette.accentPrimary)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(l("nested_eml.sheet.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                    if let inspection = currentInspection {
                        if inspection.isDemoSample {
                            tagBadge(l("nested_eml.demo.badge"), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                        }
                        if inspection.depth > 0 {
                            tagBadge(lf("nested_eml.depth.badge", Int64(inspection.depth), Int64(inspection.maxDepth)),
                                     fg: palette.accentWarning, bg: palette.accentWarningSoft)
                        }
                        if inspection.isTruncated {
                            tagBadge(l("nested_eml.truncated.badge"), fg: palette.accentDanger, bg: palette.accentDangerSoft)
                        }
                    }
                }
                Text(l("nested_eml.sheet.subtitle")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            aiDecoderToggleButton

            PlumeIconButton(
                systemImage: "xmark", size: 26, iconSize: 11,
                helpText: l("nested_eml.action.close"), accessibilityLabelText: l("nested_eml.action.close")
            ) { dismiss() }
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasDetail)
    }

    private var demoBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "sparkles").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(palette.accentPrimary)
            Text(l("nested_eml.demo.banner")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            Spacer()
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, 6)
        .background(palette.accentPrimarySoft.opacity(0.65))
    }

    private func messageMetadataCard(_ inspection: NestedEmlInspection) -> some View {
        let msg = inspection.message
        let sizeText = AttachmentSizeFormatter.format(bytes: UInt64(max(0, inspection.sizeBytes)), localeCode: localeCode)
        return VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(alignment: .firstTextBaseline, spacing: PlumeMetrics.space2) {
                Text(msg.displaySubject(localeCode: localeCode))
                    .plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                    .textSelection(.enabled).lineLimit(2)
                Spacer(minLength: PlumeMetrics.space2)
                Text("\(inspection.fileName) · \(sizeText)")
                    .font(.system(size: 11, weight: .medium, design: .monospaced)).foregroundStyle(palette.inkTertiary)
                    .lineLimit(1).truncationMode(.middle)
            }

            VStack(alignment: .leading, spacing: 3) {
                metaRow(label: l("nested_eml.meta.from"), value: msg.displaySender(localeCode: localeCode))
                if !msg.to.isEmpty { metaRow(label: l("nested_eml.meta.to"), value: msg.to) }
                if !msg.cc.isEmpty { metaRow(label: l("nested_eml.meta.cc"), value: msg.cc) }
                HStack(spacing: PlumeMetrics.space4) {
                    if !msg.dateRaw.isEmpty { metaRow(label: l("nested_eml.meta.date"), value: msg.dateRaw) }
                    if !msg.messageId.isEmpty { metaRow(label: l("nested_eml.meta.message_id"), value: msg.messageId, monospaced: true) }
                }
            }
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasList)
    }

    private func metaRow(label: String, value: String, monospaced: Bool = false) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: PlumeMetrics.space2) {
            Text(label).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary).frame(width: 66, alignment: .leading)
            Text(value).font(monospaced ? .system(size: 11, design: .monospaced) : PlumeTypography.caption.font)
                .foregroundStyle(palette.inkSecondary).textSelection(.enabled).lineLimit(1).truncationMode(.middle)
        }
    }

    private func securityTelemetryStrip(_ sec: NestedEmlSecuritySummary) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    if !sec.hasRiskSignals {
                        telemetryPill("checkmark.shield.fill", l("nested_eml.security.clean"), palette.accentSuccess, palette.accentSuccessSoft)
                    }
                    if sec.blockedRemoteImageCount > 0 {
                        telemetryPill("eye.slash.fill", lf("nested_eml.security.blocked_images", Int64(sec.blockedRemoteImageCount)),
                                      palette.accentWarning, palette.accentWarningSoft)
                    }
                    if sec.blockedScriptCount > 0 {
                        telemetryPill("xmark.shield.fill", lf("nested_eml.security.blocked_scripts", Int64(sec.blockedScriptCount)),
                                      palette.accentDanger, palette.accentDangerSoft)
                    }
                    if sec.replyToMismatch, let replyTo = sec.replyToAddress {
                        telemetryPill("exclamationmark.triangle.fill", lf("nested_eml.security.reply_to_mismatch", replyTo),
                                      palette.accentDanger, palette.accentDangerSoft)
                    }
                    if !sec.suspiciousHostHints.isEmpty {
                        telemetryPill("globe.badge.chevron.backward",
                                      lf("nested_eml.security.punycode_hint", sec.suspiciousHostHints.joined(separator: ", ")),
                                      palette.accentDanger, palette.accentDangerSoft)
                    }
                }
            }
            if let auth = sec.authResultsSnippet, !auth.isEmpty {
                HStack(spacing: 6) {
                    Text(l("nested_eml.security.auth_label")).font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.inkTertiary)
                    Text(auth).font(.system(size: 10.5, design: .monospaced)).foregroundStyle(palette.inkSecondary)
                        .lineLimit(1).truncationMode(.tail).textSelection(.enabled)
                }
            }
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, 8).background(palette.surfaceCard)
    }

    private func telemetryPill(_ icon: String, _ text: String, _ fg: Color, _ bg: Color) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon).font(.system(size: 10.5, weight: .semibold))
            Text(text).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold)
        }
        .foregroundStyle(fg).padding(.horizontal, 8).padding(.vertical, 3.5)
        .background(Capsule().fill(bg)).fixedSize(horizontal: true, vertical: false)
    }

    // MARK: - Tabs

    private func tabSwitcherBar(_ inspection: NestedEmlInspection) -> some View {
        HStack(spacing: PlumeMetrics.space2) {
            HStack(spacing: 3) {
                ForEach(NestedEmlViewTab.allCases) { tab in
                    let isSelected = activeTab == tab
                    Button { activeTab = tab } label: {
                        HStack(spacing: 5) {
                            Text(tab.localizedTitle(localeCode: localeCode))
                                .plumeFont(PlumeTypography.caption).fontWeight(isSelected ? .semibold : .medium)
                            if tab == .headers { tabCountBadge(inspection.headers.count, selected: isSelected) }
                            else if tab == .attachments { tabCountBadge(inspection.message.attachments.count, selected: isSelected) }
                        }
                        .foregroundStyle(isSelected ? palette.inkPrimary : palette.inkSecondary)
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1).fill(isSelected ? palette.surfaceCardElevated : Color.clear))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(3)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            Spacer()
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space2).background(palette.canvasDetail)
    }

    private func tabCountBadge(_ count: Int, selected: Bool) -> some View {
        Text("\(count)").font(.system(size: 10, weight: .semibold, design: .monospaced))
            .foregroundStyle(selected ? palette.accentPrimary : palette.inkTertiary)
            .padding(.horizontal, 5).padding(.vertical, 1)
            .background(Capsule().fill(selected ? palette.accentPrimarySoft : palette.surfaceCard))
    }

    private func previewTab(_ inspection: NestedEmlInspection) -> some View {
        let bodyText = inspection.message.sanitizedPreviewText.trimmingCharacters(in: .whitespacesAndNewlines)
        return VStack(spacing: 0) {
            if inspection.message.hasHtml {
                HStack(spacing: 6) {
                    Image(systemName: "shield.lefthalf.filled").font(.system(size: 11)).foregroundStyle(palette.accentSuccess)
                    Text(l("nested_eml.preview.safe_notice")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                    Spacer()
                }
                .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, 6).background(palette.accentSuccessSoft.opacity(0.45))
                Divider().overlay(palette.borderSubtle)
            }
            if bodyText.isEmpty {
                emptyTabState(icon: "doc.plaintext", message: l("nested_eml.preview.empty"))
            } else {
                ScrollView {
                    Text(bodyText).plumeFont(PlumeTypography.body).foregroundStyle(palette.inkPrimary)
                        .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(PlumeMetrics.space4)
                }
            }
        }
        .background(palette.canvasDetail)
    }

    private var headersTab: some View {
        VStack(spacing: 0) {
            HStack(spacing: PlumeMetrics.space2) {
                searchField(placeholder: l("nested_eml.headers.search_placeholder"), text: $headerSearchQuery)
                Button { securityHeadersOnly.toggle() } label: {
                    HStack(spacing: 5) {
                        Image(systemName: securityHeadersOnly ? "checkmark.shield.fill" : "shield").font(.system(size: 11, weight: .semibold))
                        Text(l("nested_eml.headers.security_only")).plumeFont(PlumeTypography.timestamp).fontWeight(.medium)
                    }
                    .foregroundStyle(securityHeadersOnly ? palette.accentPrimary : palette.inkSecondary)
                    .padding(.horizontal, 10).padding(.vertical, 5.5)
                    .background(Capsule().fill(securityHeadersOnly ? palette.accentPrimarySoft : palette.surfaceSubtle))
                    .overlay(Capsule().strokeBorder(securityHeadersOnly ? palette.accentPrimary.opacity(0.35) : palette.borderSubtle, lineWidth: 1))
                }.buttonStyle(.plain)
                Spacer()
            }
            .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space2)
            Divider().overlay(palette.borderSubtle)

            if filteredHeaders.isEmpty {
                emptyTabState(icon: "list.bullet.rectangle", message: l("nested_eml.headers.empty"))
            } else {
                ScrollView {
                    LazyVStack(spacing: 6) {
                        ForEach(filteredHeaders) { headerEntryRow($0) }
                    }.padding(PlumeMetrics.space4)
                }
            }
        }
        .background(palette.canvasDetail)
    }

    private func headerEntryRow(_ header: NestedEmlHeaderEntry) -> some View {
        HStack(alignment: .top, spacing: PlumeMetrics.space3) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(header.name).font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(header.isSecurityRelevant ? palette.accentPrimary : palette.inkPrimary)
                    if header.isSecurityRelevant {
                        tagBadge(l("nested_eml.headers.security_badge"), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                    }
                }
                Text(header.value).font(.system(size: 11.5, design: .monospaced)).foregroundStyle(palette.inkSecondary)
                    .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Button {
                NSPasteboard.general.clearContents(); NSPasteboard.general.setString(header.value, forType: .string)
                feedbackMessage = lf("nested_eml.feedback.copied_header", header.name); feedbackIsError = false
            } label: {
                Image(systemName: "doc.on.doc").font(.system(size: 11, weight: .medium)).foregroundStyle(palette.inkSecondary)
                    .padding(6).background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.surfaceCard))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
            .buttonStyle(.plain).help(l("nested_eml.headers.copy_value"))
        }
        .padding(.horizontal, PlumeMetrics.space3).padding(.vertical, 8)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
            .fill(header.isSecurityRelevant ? palette.accentPrimarySoft.opacity(0.32) : palette.surfaceSubtle))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
            .strokeBorder(header.isSecurityRelevant ? palette.accentPrimary.opacity(0.25) : palette.borderSubtle, lineWidth: 1))
    }

    private func attachmentsTab(_ inspection: NestedEmlInspection) -> some View {
        let attachments = inspection.message.attachments
        return Group {
            if attachments.isEmpty {
                emptyTabState(icon: "paperclip", message: l("nested_eml.attachments.empty"))
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(attachments) { nestedAttachmentRow($0, inspection: inspection) }
                    }.padding(PlumeMetrics.space4)
                }
            }
        }.background(palette.canvasDetail)
    }

    private func nestedAttachmentRow(_ att: LocalArchiveAttachment, inspection: NestedEmlInspection) -> some View {
        let isNestedEml = NestedEmlViewerEngine.isNestedEmlAttachment(filename: att.safeFilename, contentType: att.contentType)
        let canDrillIn = isNestedEml && inspection.depth < inspection.maxDepth
        let sizeText = AttachmentSizeFormatter.format(bytes: UInt64(max(0, att.sizeBytes)), localeCode: localeCode)

        return HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard)
                Image(systemName: isNestedEml ? "envelope.open.fill" : "doc.fill").font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(isNestedEml ? palette.accentPrimary : palette.inkSecondary)
            }.frame(width: 34, height: 34)

            VStack(alignment: .leading, spacing: 2) {
                Text(att.safeFilename).plumeFont(PlumeTypography.callout).fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary).lineLimit(1).truncationMode(.middle)
                Text("\(att.contentType) · \(sizeText)").font(.system(size: 11, design: .monospaced)).foregroundStyle(palette.inkSecondary)
            }

            Spacer(minLength: PlumeMetrics.space2)

            if isNestedEml {
                if canDrillIn {
                    Button { drillIntoNestedAttachment(att, parentDepth: inspection.depth) } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "arrow.down.right.circle.fill").font(.system(size: 11, weight: .semibold))
                            Text(l("nested_eml.attachments.inspect_nested")).plumeFont(PlumeTypography.caption).fontWeight(.semibold)
                        }
                        .foregroundStyle(palette.accentPrimary).padding(.horizontal, 10).padding(.vertical, 6)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentPrimarySoft))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.accentPrimary.opacity(0.3), lineWidth: 1))
                    }.buttonStyle(PlumePressButtonStyle()).focusEffectDisabled()
                } else {
                    tagBadge(l("nested_eml.attachments.depth_limit_hint"), fg: palette.accentWarning, bg: palette.accentWarningSoft)
                }
            }

            secondaryActionButton(icon: "square.and.arrow.down", title: l("nested_eml.attachments.save"), compact: true) {
                saveNestedAttachment(att)
            }
        }
        .padding(.horizontal, PlumeMetrics.space3).padding(.vertical, 9)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.surfaceSubtle))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private var rawSourceTab: some View {
        VStack(spacing: 0) {
            HStack(spacing: PlumeMetrics.space2) {
                searchField(placeholder: l("nested_eml.raw.search_placeholder"), text: $rawSearchQuery)
                Spacer()
                secondaryActionButton(icon: "doc.on.doc", title: l("nested_eml.raw.copy"), compact: true) { copyRawSource() }
            }
            .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space2)
            Divider().overlay(palette.borderSubtle)

            if filteredRawLines.isEmpty {
                emptyTabState(icon: "text.magnifyingglass", message: lf("nested_eml.raw.no_matches", rawSearchQuery))
            } else {
                ScrollView {
                    Text(filteredRawLines.joined(separator: "\n")).font(.system(size: 11.5, design: .monospaced))
                        .foregroundStyle(palette.inkSecondary).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(PlumeMetrics.space4)
                }
            }
        }.background(palette.canvasDetail)
    }

    // MARK: - Footer & Shared Components

    private var footerBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            secondaryActionButton(icon: "doc.on.doc", title: l("nested_eml.action.copy_markdown")) { copyMarkdownSummary() }
                .disabled(currentInspection == nil)
            secondaryActionButton(icon: "square.and.arrow.up", title: l("nested_eml.action.export_eml")) { exportCurrentEml() }
                .disabled(currentFrame == nil)
            Spacer()
            Button { dismiss() } label: {
                Text(l("nested_eml.action.close")).plumeFont(PlumeTypography.caption).fontWeight(.semibold)
                    .foregroundStyle(palette.inkOnAccent).padding(.horizontal, PlumeMetrics.space3 + 4).padding(.vertical, 7)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentPrimary))
            }.buttonStyle(PlumePressButtonStyle()).focusEffectDisabled()
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space3).background(palette.canvasDetail)
    }

    private func secondaryActionButton(icon: String, title: String, compact: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 11, weight: .semibold))
                Text(title).plumeFont(PlumeTypography.caption).fontWeight(.medium)
            }
            .foregroundStyle(palette.inkPrimary)
            .padding(.horizontal, compact ? 10 : PlumeMetrics.space3).padding(.vertical, compact ? 5.5 : 6.5)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + (compact ? 0 : 1)).fill(compact ? palette.surfaceCard : palette.surfaceSubtle))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + (compact ? 0 : 1)).strokeBorder(palette.borderSubtle, lineWidth: 1))
        }.buttonStyle(PlumePressButtonStyle()).focusEffectDisabled()
    }

    private func searchField(placeholder: String, text: Binding<String>) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").font(.system(size: 11.5, weight: .medium)).foregroundStyle(palette.inkTertiary)
            TextField(placeholder, text: text).textFieldStyle(.plain).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary)
            if !text.wrappedValue.isEmpty {
                Button { text.wrappedValue = "" } label: {
                    Image(systemName: "xmark.circle.fill").font(.system(size: 11)).foregroundStyle(palette.inkTertiary)
                }.buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 9).padding(.vertical, 5.5).frame(width: 260)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.surfaceSubtle))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func emptyTabState(icon: String, message: String) -> some View {
        VStack(spacing: PlumeMetrics.space2) {
            Spacer(); Image(systemName: icon).font(.system(size: 24)).foregroundStyle(palette.inkTertiary)
            Text(message).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).multilineTextAlignment(.center); Spacer()
        }.frame(maxWidth: .infinity, maxHeight: .infinity).padding(PlumeMetrics.space5)
    }

    private var loadingState: some View {
        VStack(spacing: PlumeMetrics.space3) {
            Spacer(); ProgressView().controlSize(.regular)
            Text(l("nested_eml.loading")).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary); Spacer()
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func errorState(_ message: String) -> some View {
        VStack(spacing: PlumeMetrics.space3) {
            Spacer(); Image(systemName: "exclamationmark.triangle").font(.system(size: 28, weight: .medium)).foregroundStyle(palette.accentWarning)
            Text(message).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary).multilineTextAlignment(.center).frame(maxWidth: 440); Spacer()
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

    private func tagBadge(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text).font(.system(size: 10, weight: .semibold)).foregroundStyle(fg)
            .padding(.horizontal, 6).padding(.vertical, 2).background(Capsule().fill(bg)).fixedSize(horizontal: true, vertical: false)
    }

    // MARK: - Actions

    private func loadInitial() async {
        if !aiLanguageInitialized {
            aiTargetLanguage = TranslationTargetLanguage.from(code: localeCode)
            aiLanguageInitialized = true
        }
        resetAiStateForFrameChange()
        isLoading = true; errorMessage = nil; feedbackMessage = nil; stack = []
        var resolvedData: Data?; var resolvedDemo = false

        do {
            let download = try await store.client.downloadAttachment(messageId: item.messageId, partId: item.partId)
            if let decoded = Data(base64Encoded: download.dataBase64, options: .ignoreUnknownCharacters), !decoded.isEmpty {
                resolvedData = decoded
            }
        } catch {
            if !isDemoActive {
                errorMessage = lf("nested_eml.error.load_failed", error.localizedDescription); isLoading = false; return
            }
        }

        if resolvedData == nil && isDemoActive { resolvedData = NestedEmlViewerEngine.makeDemoEml(); resolvedDemo = true }
        guard let data = resolvedData else { errorMessage = l("nested_eml.error.empty_data"); isLoading = false; return }

        do {
            let inspection = try NestedEmlViewerEngine.inspect(
                data: data, fileName: item.filename, depth: 0, localeCode: localeCode, isDemoSample: resolvedDemo
            )
            stack = [InspectionFrame(rawData: data, inspection: inspection)]
        } catch let error as NestedEmlError {
            errorMessage = error.localizedMessage(localeCode: localeCode)
        } catch {
            errorMessage = lf("nested_eml.error.load_failed", error.localizedDescription)
        }
        isLoading = false
    }

    private func drillIntoNestedAttachment(_ attachment: LocalArchiveAttachment, parentDepth: Int) {
        do {
            let next = try NestedEmlViewerEngine.inspectNestedAttachment(attachment, parentDepth: parentDepth, localeCode: localeCode)
            stack.append(InspectionFrame(rawData: attachment.data, inspection: next))
            activeTab = .preview; headerSearchQuery = ""; rawSearchQuery = ""; feedbackMessage = nil
            resetAiStateForFrameChange(rerunIfDrawerOpen: true)
        } catch let error as NestedEmlError {
            feedbackMessage = error.localizedMessage(localeCode: localeCode); feedbackIsError = true
        } catch {
            feedbackMessage = error.localizedDescription; feedbackIsError = true
        }
    }

    private func popNestedFrame() {
        guard stack.count > 1 else { return }
        stack.removeLast(); activeTab = .preview; headerSearchQuery = ""; rawSearchQuery = ""; feedbackMessage = nil
        resetAiStateForFrameChange(rerunIfDrawerOpen: true)
    }

    private func copyMarkdownSummary() {
        guard let inspection = currentInspection else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(NestedEmlViewerEngine.buildMarkdownSummary(inspection, localeCode: localeCode), forType: .string)
        feedbackMessage = l("nested_eml.feedback.copied_markdown"); feedbackIsError = false
    }

    private func copyRawSource() {
        guard let rawSource = currentInspection?.message.rawSource else { return }
        NSPasteboard.general.clearContents(); NSPasteboard.general.setString(rawSource, forType: .string)
        feedbackMessage = l("nested_eml.feedback.copied_raw"); feedbackIsError = false
    }

    private func exportCurrentEml() {
        guard let frame = currentFrame else { return }
        let safeBase = LocalArchiveParser.sanitizeFilename(frame.inspection.fileName)
        let targetName = safeBase.lowercased().hasSuffix(".eml") ? safeBase : "\(safeBase).eml"
        saveBytes(frame.rawData, defaultFilename: targetName, title: l("nested_eml.save_panel.export_eml"))
    }

    private func saveNestedAttachment(_ attachment: LocalArchiveAttachment) {
        saveBytes(attachment.data, defaultFilename: attachment.safeFilename, title: l("nested_eml.save_panel.save_attachment"))
    }

    private func saveBytes(_ data: Data, defaultFilename: String, title: String) {
        let panel = NSSavePanel(); panel.title = title; panel.canCreateDirectories = true; panel.nameFieldStringValue = defaultFilename
        if let ext = defaultFilename.split(separator: ".").last, let utType = UTType(filenameExtension: String(ext)) {
            panel.allowedContentTypes = [utType]
        }
        guard panel.runModal() == .OK, let destURL = panel.url else { return }
        do {
            try data.write(to: destURL, options: .atomic)
            let sizeStr = AttachmentSizeFormatter.format(bytes: UInt64(max(0, data.count)), localeCode: localeCode)
            feedbackMessage = lf("nested_eml.feedback.saved_file", destURL.lastPathComponent, sizeStr); feedbackIsError = false
        } catch {
            feedbackMessage = lf("nested_eml.feedback.save_failed", error.localizedDescription); feedbackIsError = true
        }
    }

    private func l(_ key: String) -> String { NestedEmlViewerL10n.string(key, localeCode: localeCode) }
    private func lf(_ key: String, _ args: CVarArg...) -> String {
        String(format: NestedEmlViewerL10n.string(key, localeCode: localeCode), locale: Locale(identifier: localeCode), arguments: args)
    }
}
