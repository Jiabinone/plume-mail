import AppKit
import PlumeModels
import PlumeAppCore
import PlumePrivacyKit
import PlumePrivacyUI
import SwiftUI
import UniformTypeIdentifiers

/// 780x560 Atelier sheet for cross-mailbox Bounce/NDR diagnostics, contact hygiene
/// suppression management, Compose fix-and-resend, and CSV/Markdown audit export.
struct BounceRecoverySheetView: View {
    @Bindable var store: AppStore

    @Environment(\.dismiss) var dismiss
    @Environment(\.openWindow) var openWindow
    @Environment(\.openSettings) var openSettings
    @Environment(\.plumePalette) var palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    @State private var hygieneSnapshot: BounceHygieneSnapshot = .empty
    @State private var activeFilter: BounceRecoveryFilter = .all
    @State private var onlyOpen: Bool = false
    @State private var searchQuery: String = ""
    @State private var hoveredItemId: String? = nil
    @State private var feedbackMessage: String? = nil
    @State private var feedbackIsError: Bool = false
    @State private var lastExportURL: URL? = nil

    @State var showAiForensicsDrawer: Bool = false
    @State var aiSelectedItemId: String? = nil
    @State var aiTargetLanguage: TranslationTargetLanguage = .en
    @State var aiAudience: BounceAiAudience = .plainLanguageUser
    @State var aiReport: BounceAiForensicReport? = nil
    @State var aiIsRunning: Bool = false
    @State var aiErrorMessage: String? = nil
    @State var aiOutreachItem: BounceDiagnosticItem? = nil
    @State var aiOutreachIntent: BounceAiOutreachIntent? = nil
    @State var aiTask: Task<Void, Never>? = nil
    @State var hasInitializedAiPrefs: Bool = false

    var localeCode: String { store.effectiveLocaleCode }
    var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo") }
    private var bounceStore: BounceRecoveryStore { BounceRecoveryStore.shared(isDemoMode: isDemoActive) }

    private var ownAddresses: Set<String> {
        Set(store.accounts.map { BounceRecoveryStore.normalizeRecipient($0.email.address) })
    }

    private var scannedItems: [BounceDiagnosticItem] {
        var combined = store.messages
        let existingIds = Set(combined.map(\.id))
        for msg in store.recentUnreadMessages where !existingIds.contains(msg.id) {
            combined.append(msg)
        }
        var detailsById: [String: MessageDetail] = [:]
        if let detail = store.selectedDetail {
            detailsById[detail.summary.id] = detail
        }
        return BounceRecoveryEngine.scanMessages(
            combined,
            detailsById: detailsById,
            ownAddresses: ownAddresses,
            hygieneState: hygieneSnapshot
        )
    }

    var allItems: [BounceDiagnosticItem] {
        let real = scannedItems
        if real.isEmpty && isDemoActive {
            return BounceRecoveryEngine.demoShowcaseItems(
                localeCode: localeCode,
                hygieneState: hygieneSnapshot
            )
        }
        return real
    }

    private var isShowingDemoSamples: Bool {
        allItems.contains(where: \.isDemoSample)
    }

    private var summary: BounceSummary {
        BounceRecoveryEngine.summarize(allItems)
    }

    var filteredItems: [BounceDiagnosticItem] {
        BounceRecoveryEngine.filter(
            allItems,
            filter: activeFilter,
            onlyOpen: onlyOpen,
            query: searchQuery
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Rectangle().fill(palette.borderSubtle).frame(height: 1)

            aiForensicsDrawerSlot

            VStack(spacing: PlumeMetrics.space3) {
                kpiStrip
                controlsRow
                listContent
            }
            .padding(PlumeMetrics.space4)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(palette.canvasDetail)

            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            footerBar
        }
        .frame(width: 780, height: 560)
        .background(palette.canvasDetail)
        .onAppear {
            hygieneSnapshot = bounceStore.snapshot()
            initializeAiForensicsIfNeeded()
        }
        .onDisappear {
            aiTask?.cancel()
            aiTask = nil
        }
        .onReceive(NotificationCenter.default.publisher(for: BounceRecoveryStore.didChangeNotification)) { _ in
            hygieneSnapshot = bounceStore.snapshot()
        }
        .sheet(item: $aiOutreachItem) { item in
            aiOutreachSheetContent(for: item)
        }
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .fill(palette.accentDangerSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentDanger.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "envelope.badge.shield.half.filled")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(palette.accentDanger)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 7) {
                    Text(l("bounce.sheet.title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)

                    Text(lf("bounce.sheet.open_badge", Int64(summary.openCount)))
                        .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                        .foregroundStyle(summary.openCount > 0 ? palette.accentDanger : palette.accentSuccess)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(summary.openCount > 0 ? palette.accentDangerSoft : palette.accentSuccessSoft))
                        .fixedSize(horizontal: true, vertical: false)

                    if isShowingDemoSamples {
                        Text(l("bounce.sheet.demo_badge"))
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(palette.accentAi)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(palette.accentAiSoft))
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }

                Text(l("bounce.sheet.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            aiForensicsHeaderButton

            Button {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    hygieneSnapshot = bounceStore.snapshot()
                }
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(palette.inkSecondary)
                    .frame(width: 26, height: 26)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
            .help(l("bounce.sheet.refresh"))
            .accessibilityLabel(l("bounce.sheet.refresh"))

            Button { dismiss() } label: {
                Text(l("bounce.sheet.close"))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
    }

    // MARK: - KPI Strip

    private var kpiStrip: some View {
        HStack(spacing: PlumeMetrics.space2) {
            kpiCard("bounce.kpi.total", count: summary.totalCount, icon: "tray.full.fill", tint: palette.inkPrimary, softTint: palette.surfaceSubtle, filter: .all)
            kpiCard("bounce.kpi.hard", count: summary.hardCount, icon: BounceFailureKind.hardBounce.systemImage, tint: palette.accentDanger, softTint: palette.accentDangerSoft, filter: .hardBounce)
            kpiCard("bounce.kpi.mailbox_full", count: summary.mailboxFullCount, icon: BounceFailureKind.mailboxFull.systemImage, tint: palette.accentWarning, softTint: palette.accentWarningSoft, filter: .mailboxFull)
            kpiCard("bounce.kpi.policy_block", count: summary.policyBlockCount, icon: BounceFailureKind.policyBlock.systemImage, tint: palette.accentDanger, softTint: palette.accentDangerSoft, filter: .policyBlock)
            kpiCard("bounce.kpi.suppressed", count: summary.suppressedCount, icon: "hand.raised.fill", tint: palette.accentAi, softTint: palette.accentAiSoft, filter: .suppressed)
        }
    }

    private func kpiCard(_ key: String, count: Int, icon: String, tint: Color, softTint: Color, filter targetFilter: BounceRecoveryFilter) -> some View {
        let isActive = activeFilter == targetFilter
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                activeFilter = (isActive && targetFilter != .all) ? .all : targetFilter
            }
        } label: {
            HStack(spacing: PlumeMetrics.space2) {
                ZStack {
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(softTint)
                    Image(systemName: icon)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(tint)
                }
                .frame(width: 26, height: 26)

                VStack(alignment: .leading, spacing: 1) {
                    Text("\(count)")
                        .font(.system(size: 15, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundStyle(palette.inkPrimary)
                    Text(l(key))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 7)
            .background(shape.fill(isActive ? softTint.opacity(palette.isDark ? 0.45 : 0.72) : palette.surfaceCard))
            .overlay(shape.strokeBorder(isActive ? tint.opacity(palette.isDark ? 0.55 : 0.42) : palette.borderSubtle, lineWidth: isActive ? 1.25 : 1))
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .frame(maxWidth: .infinity)
    }

    // MARK: - Filter & Search Controls

    private var controlsRow: some View {
        HStack(spacing: PlumeMetrics.space2) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    ForEach(BounceRecoveryFilter.allCases) { filter in
                        let isSelected = activeFilter == filter
                        Button {
                            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                                activeFilter = filter
                            }
                        } label: {
                            Text(filter.localizedTitle(localeCode: localeCode))
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(isSelected ? .semibold : .medium)
                                .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkSecondary)
                                .lineLimit(1)
                                .padding(.horizontal, 8.5)
                                .padding(.vertical, 4.5)
                                .background(Capsule().fill(isSelected ? palette.accentPrimarySoft : palette.surfaceCard))
                                .overlay(
                                    Capsule().strokeBorder(
                                        isSelected ? palette.accentPrimary.opacity(0.32) : palette.borderSubtle,
                                        lineWidth: 1
                                    )
                                )
                        }
                        .buttonStyle(PlumePressButtonStyle())
                        .focusEffectDisabled()
                        .fixedSize(horizontal: true, vertical: false)
                    }
                }
            }

            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(palette.inkTertiary)
                TextField(l("bounce.search.placeholder"), text: $searchQuery)
                    .textFieldStyle(.plain)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkPrimary)
                if !searchQuery.isEmpty {
                    PlumeIconButton(
                        systemImage: "xmark.circle.fill",
                        size: 16,
                        iconSize: 10.5,
                        helpText: l("bounce.search.clear"),
                        accessibilityLabelText: l("bounce.search.clear")
                    ) {
                        searchQuery = ""
                    }
                }
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .frame(width: 210)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))

            Button {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    onlyOpen.toggle()
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: onlyOpen ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
                        .font(.system(size: 11, weight: .semibold))
                    Text(l(onlyOpen ? "bounce.toggle.only_open" : "bounce.toggle.show_all"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                        .lineLimit(1)
                }
                .foregroundStyle(onlyOpen ? palette.accentPrimary : palette.inkSecondary)
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(Capsule().fill(onlyOpen ? palette.accentPrimarySoft : palette.surfaceCard))
                .overlay(
                    Capsule().strokeBorder(
                        onlyOpen ? palette.accentPrimary.opacity(0.32) : palette.borderSubtle,
                        lineWidth: 1
                    )
                )
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
            .fixedSize(horizontal: true, vertical: false)
        }
    }

    // MARK: - List Content

    private var listContent: some View {
        Group {
            if filteredItems.isEmpty {
                VStack(spacing: PlumeMetrics.space2 + 2) {
                    Spacer()
                    Image(systemName: allItems.isEmpty ? "checkmark.shield.fill" : "line.3.horizontal.decrease.circle")
                        .font(.system(size: 28, weight: .medium))
                        .foregroundStyle(allItems.isEmpty ? palette.accentSuccess : palette.inkTertiary)
                    Text(l(allItems.isEmpty ? "bounce.empty.all.title" : "bounce.empty.filtered.title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                    Text(l(allItems.isEmpty ? "bounce.empty.all.subtitle" : "bounce.empty.filtered.subtitle"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 420)
                    if !allItems.isEmpty {
                        Button {
                            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                                activeFilter = .all
                                onlyOpen = false
                                searchQuery = ""
                            }
                        } label: {
                            Text(l("bounce.empty.reset_filters"))
                        }
                        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                        .padding(.top, 4)
                    }
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: PlumeMetrics.space2 + 2) {
                        ForEach(filteredItems) { item in
                            diagnosticRowCard(item)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func diagnosticRowCard(_ item: BounceDiagnosticItem) -> some View {
        let isHovered = hoveredItemId == item.id
        let isSuppressed = item.resolutionState == .suppressed
        let isResolved = item.resolutionState == .resolved
        let tint = kindTint(for: item.failureKind)
        let softTint = kindSoftFill(for: item.failureKind)
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)

        return VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 7) {
                HStack(spacing: 4) {
                    Image(systemName: item.failureKind.systemImage)
                        .font(.system(size: 10, weight: .semibold))
                    Text(item.failureKind.localizedTitle(localeCode: localeCode))
                        .font(.system(size: 10.5, weight: .semibold))
                }
                .foregroundStyle(tint)
                .padding(.horizontal, 7.5)
                .padding(.vertical, 2.5)
                .background(Capsule().fill(softTint))
                .fixedSize(horizontal: true, vertical: false)

                if let code = item.formattedStatusBadge {
                    Text(code)
                        .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(palette.inkPrimary)
                        .padding(.horizontal, 6.5)
                        .padding(.vertical, 2)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1).fill(palette.surfaceSubtle))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1).strokeBorder(palette.borderSubtle, lineWidth: 1))
                        .fixedSize(horizontal: true, vertical: false)
                }

                Text(
                    item.failedRecipient.isEmpty
                        ? l("bounce.card.unknown_recipient")
                        : item.failedRecipient
                )
                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)
                .truncationMode(.middle)

                if let mta = item.remoteMta, !mta.isEmpty {
                    Text("· \(mta)")
                        .font(.system(size: 10.5, weight: .regular, design: .monospaced))
                        .foregroundStyle(palette.inkTertiary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }

                Spacer(minLength: PlumeMetrics.space2)

                if item.isDemoSample {
                    Text(l("bounce.row.demo_tag"))
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(palette.accentAi)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(palette.accentAiSoft))
                        .fixedSize(horizontal: true, vertical: false)
                }

                statePill(for: item.resolutionState, kindTint: tint, kindSoftFill: softTint)
            }

            if !item.originalSubject.isEmpty {
                HStack(spacing: 5) {
                    Text(l("bounce.card.original_subject_label"))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                    Text(item.originalSubject)
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }

            if !item.diagnosticReason.isEmpty {
                Text(item.diagnosticReason)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: 6) {
                if !item.failedRecipient.isEmpty {
                    rowActionButton(l("bounce.row.copy"), icon: "doc.on.doc", tint: palette.inkPrimary, softFill: palette.surfaceSubtle) {
                        copyAddress(item.failedRecipient)
                    }
                    rowActionButton(
                        l(isSuppressed ? "bounce.row.unsuppress" : "bounce.row.suppress"),
                        icon: isSuppressed ? "hand.raised.slash" : "hand.raised.fill",
                        tint: isSuppressed ? palette.accentAi : palette.accentDanger,
                        softFill: isSuppressed ? palette.accentAiSoft : palette.accentDangerSoft
                    ) { toggleSuppression(item) }
                }

                rowActionButton(
                    l(isResolved ? "bounce.row.reopen" : "bounce.row.resolve"),
                    icon: isResolved ? "arrow.uturn.backward" : "checkmark.circle",
                    tint: isResolved ? palette.inkSecondary : palette.accentSuccess,
                    softFill: isResolved ? palette.surfaceSubtle : palette.accentSuccessSoft
                ) { toggleResolved(item) }

                Spacer(minLength: PlumeMetrics.space2)

                rowAiForensicsButton(item)
                rowActionButton(l("bounce.row.locate"), icon: "envelope.open", tint: palette.inkPrimary, softFill: palette.surfaceSubtle, helpText: l("bounce.row.locate_help")) {
                    locateOriginalBounce(item)
                }
                rowActionButton(l("bounce.row.fix_resend"), icon: "paperplane.fill", tint: palette.accentPrimary, softFill: palette.accentPrimarySoft, helpText: l("bounce.row.fix_resend_help")) {
                    fixAndResend(item)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(shape.fill(isHovered ? palette.surfaceCardElevated : palette.surfaceCard))
        .overlay(
            shape.strokeBorder(
                isHovered ? palette.borderStrong : palette.borderSubtle,
                lineWidth: 1
            )
        )
        .onHover { hovering in
            hoveredItemId = hovering ? item.id : (hoveredItemId == item.id ? nil : hoveredItemId)
        }
        .animation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion), value: isHovered)
    }

    private func statePill(
        for state: BounceResolutionState,
        kindTint: Color,
        kindSoftFill: Color
    ) -> some View {
        let (fg, bg): (Color, Color) = switch state {
        case .open: (kindTint, kindSoftFill)
        case .suppressed: (palette.accentAi, palette.accentAiSoft)
        case .resolved: (palette.accentSuccess, palette.accentSuccessSoft)
        }
        return Text(state.localizedTitle(localeCode: localeCode))
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(fg)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Capsule().fill(bg))
            .fixedSize(horizontal: true, vertical: false)
    }

    private func rowActionButton(
        _ title: String,
        icon: String,
        tint: Color,
        softFill: Color,
        helpText: String? = nil,
        action: @escaping () -> Void
    ) -> some View {
        let button = Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: icon).font(.system(size: 10, weight: .semibold))
                Text(title).font(.system(size: 11, weight: .medium)).lineLimit(1)
            }
            .foregroundStyle(tint)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(softFill))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(tint.opacity(palette.isDark ? 0.28 : 0.18), lineWidth: 0.75))
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
        return Group { if let helpText { button.help(helpText) } else { button } }
    }

    // MARK: - Footer

    private var footerBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            if let feedbackMessage {
                HStack(spacing: 6) {
                    Image(systemName: feedbackIsError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(feedbackIsError ? palette.accentDanger : palette.accentSuccess)
                    Text(feedbackMessage)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(feedbackIsError ? palette.accentDanger : palette.inkPrimary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    if let lastExportURL, !feedbackIsError {
                        Button { NSWorkspace.shared.activateFileViewerSelecting([lastExportURL]) } label: {
                            Label(l("bounce.action.reveal_finder"), systemImage: "folder").lineLimit(1).fixedSize(horizontal: true, vertical: false)
                        }
                        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    }
                }
            }
            Spacer(minLength: PlumeMetrics.space2)
            Button { copyMarkdown() } label: { Label(l("bounce.action.copy_markdown"), systemImage: "doc.on.clipboard").lineLimit(1).fixedSize(horizontal: true, vertical: false) }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .disabled(filteredItems.isEmpty)
            Button { exportReport(format: .markdown) } label: { Label(l("bounce.action.export_markdown"), systemImage: "doc.richtext").lineLimit(1).fixedSize(horizontal: true, vertical: false) }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .disabled(filteredItems.isEmpty)
            Button { exportReport(format: .csv) } label: { Label(l("bounce.action.export_csv"), systemImage: "tablecells").lineLimit(1).fixedSize(horizontal: true, vertical: false) }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .disabled(filteredItems.isEmpty)
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.surfaceCard)
    }

    // MARK: - Actions

    private func copyAddress(_ address: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(address, forType: .string)
        lastExportURL = nil
        setFeedback(lf("bounce.card.toast.copied", address), isError: false)
    }

    private func toggleSuppression(_ item: BounceDiagnosticItem) {
        let next = item.resolutionState != .suppressed
        hygieneSnapshot = bounceStore.setSuppressed(item.failedRecipient, suppressed: next)
        lastExportURL = nil
        setFeedback(lf(next ? "bounce.card.toast.suppressed" : "bounce.card.toast.unsuppressed", item.failedRecipient), isError: false)
    }

    private func toggleResolved(_ item: BounceDiagnosticItem) {
        let next = item.resolutionState != .resolved
        hygieneSnapshot = bounceStore.setResolved(messageId: item.messageId, resolved: next)
        lastExportURL = nil
        setFeedback(l(next ? "bounce.card.toast.resolved" : "bounce.card.toast.reopened"), isError: false)
    }

    private func locateOriginalBounce(_ item: BounceDiagnosticItem) {
        if item.isDemoSample {
            setFeedback(lf("bounce.feedback.demo_locate_hint", item.failedRecipient.isEmpty ? item.bounceSender : item.failedRecipient), isError: false)
            return
        }
        let targetId = item.messageId
        dismiss()
        Task { await store.openMessageById(targetId) }
    }

    private func fixAndResend(_ item: BounceDiagnosticItem) {
        store.cancelActiveDraftStream()
        let draft = BounceRecoveryEngine.buildResendDraft(for: item, localeCode: localeCode)
        let accountId = store.accounts.contains(where: { $0.id == item.accountId }) ? item.accountId : store.preferredAccountId
        let body = ComposeSignatureHelper.applyInitialSignature(body: draft.body, signature: store.signatureForAccount(id: accountId))
        store.composeState = ComposeDraftState(accountId: accountId, to: draft.to, cc: "", bcc: "", subject: draft.subject, body: body, inReplyTo: nil, references: [])
        store.lastComposeError = nil
        dismiss()
        openWindow(id: "compose")
    }

    private func copyMarkdown() {
        guard !filteredItems.isEmpty else { return setFeedback(l("bounce.feedback.empty_export"), isError: true) }
        let md = BounceRecoveryEngine.exportMarkdown(items: filteredItems, summary: BounceRecoveryEngine.summarize(filteredItems), localeCode: localeCode)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(md, forType: .string)
        lastExportURL = nil
        setFeedback(lf("bounce.feedback.copied_markdown", Int64(filteredItems.count)), isError: false)
    }

    private func exportReport(format: BounceExportFormat) {
        guard !filteredItems.isEmpty else { return setFeedback(l("bounce.feedback.empty_export"), isError: true) }
        let panel = NSSavePanel()
        panel.canCreateDirectories = true
        switch format {
        case .csv:
            panel.title = l("bounce.export.csv_panel_title")
            panel.allowedContentTypes = [.commaSeparatedText]
            panel.nameFieldStringValue = l("bounce.export.csv_default_name")
        case .markdown:
            panel.title = l("bounce.export.md_panel_title")
            panel.allowedContentTypes = [UTType(filenameExtension: "md") ?? .plainText]
            panel.nameFieldStringValue = l("bounce.export.md_default_name")
        }
        guard panel.runModal() == .OK, let destURL = panel.url else { return }

        do {
            let content = switch format {
            case .csv:
                BounceRecoveryEngine.exportCSV(items: filteredItems, localeCode: localeCode, escapeFormulaInjection: true, includeUTF8BOM: true)
            case .markdown:
                BounceRecoveryEngine.exportMarkdown(items: filteredItems, summary: BounceRecoveryEngine.summarize(filteredItems), localeCode: localeCode)
            }
            try Data(content.utf8).write(to: destURL, options: .atomic)
            lastExportURL = destURL
            let feedbackKey = format == .csv ? "bounce.feedback.exported_csv" : "bounce.feedback.exported_md"
            setFeedback(lf(feedbackKey, Int64(filteredItems.count), destURL.lastPathComponent), isError: false)
        } catch {
            lastExportURL = nil
            setFeedback(lf("bounce.feedback.export_failed", error.localizedDescription), isError: true)
        }
    }

    // MARK: - Helpers

    private func kindTint(for kind: BounceFailureKind) -> Color {
        switch kind {
        case .hardBounce, .policyBlock: palette.accentDanger
        case .mailboxFull, .softBounce: palette.accentWarning
        case .unknown: palette.inkSecondary
        }
    }

    private func kindSoftFill(for kind: BounceFailureKind) -> Color {
        switch kind {
        case .hardBounce, .policyBlock: palette.accentDangerSoft
        case .mailboxFull, .softBounce: palette.accentWarningSoft
        case .unknown: palette.surfaceSubtle
        }
    }

    func setFeedback(_ message: String, isError: Bool) {
        feedbackMessage = message
        feedbackIsError = isError
    }

    private func l(_ key: String) -> String {
        BounceRecoveryL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        let template = BounceRecoveryL10n.string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }
}
