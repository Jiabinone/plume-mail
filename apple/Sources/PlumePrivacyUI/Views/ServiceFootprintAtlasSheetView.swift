#if canImport(AppKit)
import AppKit
#endif
import PlumeModels
import PlumeAppCore
import PlumePrivacyKit
import SwiftUI
import UniformTypeIdentifiers

package struct ServiceFootprintAtlasSheetView: View {
    private enum ViewMode: String, CaseIterable, Identifiable {
        case byService = "by_service"
        case byAlias = "by_alias"
        var id: String { rawValue }
    }

    private enum StatusTab: String, CaseIterable, Identifiable {
        case all, unreviewed, keep, migrate, close
        var id: String { rawValue }
        var statusFilter: ServiceMigrationStatus? {
            switch self {
            case .all: nil
            case .unreviewed: .unreviewed
            case .keep: .keep
            case .migrate: .migrate
            case .close: .close
            }
        }
    }

    @Bindable package var store: AppStore

    @Environment(\.dismiss) private var dismiss
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var statusOverrides: [String: ServiceMigrationStatus] = [:]
    @State private var viewMode: ViewMode = .byService
    @State private var selectedStatusTab: StatusTab = .all
    @State private var selectedCategory: ServiceCategory? = nil
    @State private var showPlusAliasesOnly: Bool = false
    @State private var searchQuery: String = ""
    @State private var copiedTag: String? = nil
    @State private var feedbackMessage: String? = nil
    @State private var feedbackIsError: Bool = false
    @State private var feedbackResetTask: Task<Void, Never>? = nil

    private var localeCode: String { store.effectiveLocaleCode }

    private var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }

    private var footprintStore: ServiceFootprintStore {
        ServiceFootprintStore.shared(isDemoMode: isDemoActive)
    }

    private var resolvedAtlas: (records: [ServiceAccountRecord], usesDemoShowcase: Bool) {
        ServiceFootprintEngine.effectiveRecords(
            messages: store.messages,
            accounts: store.accounts,
            statusOverrides: statusOverrides,
            isDemoActive: isDemoActive,
            localeCode: localeCode
        )
    }

    private var effectiveRecords: [ServiceAccountRecord] { resolvedAtlas.records }
    private var isUsingDemoShowcase: Bool { resolvedAtlas.usesDemoShowcase }
    private var summary: ServiceFootprintSummary { ServiceFootprintEngine.summarize(effectiveRecords) }

    private var filteredRecords: [ServiceAccountRecord] {
        ServiceFootprintEngine.filterRecords(
            effectiveRecords,
            category: viewMode == .byService ? selectedCategory : nil,
            status: selectedStatusTab.statusFilter,
            query: searchQuery
        )
    }

    private var aliasBuckets: [AliasExposureBucket] {
        let allBuckets = ServiceFootprintEngine.groupByAlias(filteredRecords)
        return showPlusAliasesOnly ? allBuckets.filter(\.isPlusAlias) : allBuckets
    }


    package init(
        store: AppStore
    ) {
        self.store = store
    }
    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            hairlineDivider
            VStack(alignment: .leading, spacing: 10) {
                kpiStrip
                controlsSection
            }
            .padding(.horizontal, PlumeMetrics.space4)
            .padding(.vertical, 12)
            hairlineDivider
            contentBody.frame(maxWidth: .infinity, maxHeight: .infinity)
            hairlineDivider
            footerBar
        }
        .frame(width: 820, height: 580)
        .background(palette.canvasDetail)
        .task {
            statusOverrides = footprintStore.allStatuses()
            footprintStore.recordScan()
        }
        .onDisappear {
            feedbackResetTask?.cancel()
            feedbackResetTask = nil
        }
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentPrimarySoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentPrimary.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "person.badge.key.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: PlumeMetrics.space2) {
                    Text(l("footprint.sheet.title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                    if isUsingDemoShowcase {
                        badgePill(text: l("footprint.sheet.demo_badge"), fg: palette.accentWarning, bg: palette.accentWarningSoft)
                    }
                }
                Text(l("footprint.sheet.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            viewModeSegmentedControl

            Button { dismiss() } label: {
                Text(l("footprint.sheet.close"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(roundedPill(radius: PlumeMetrics.radiusSm, fill: palette.surfaceCard, border: palette.borderSubtle))
            }
            .buttonStyle(PlumePressButtonStyle())
            .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasDetail)
    }

    private var viewModeSegmentedControl: some View {
        HStack(spacing: 3) {
            ForEach(ViewMode.allCases) { mode in
                let isSelected = viewMode == mode
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { viewMode = mode }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: mode == .byService ? "square.stack.3d.up.fill" : "at.badge.plus")
                            .font(.system(size: 11, weight: .semibold))
                        Text(l("footprint.view.\(mode.rawValue)"))
                    }
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(isSelected ? .semibold : .medium)
                    .foregroundStyle(isSelected ? palette.inkPrimary : palette.inkSecondary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(isSelected ? palette.surfaceCardElevated : Color.clear))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).strokeBorder(isSelected ? palette.borderSubtle : Color.clear, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .fixedSize(horizontal: true, vertical: false)
            }
        }
        .padding(3)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
    }

    // MARK: - KPI Strip

    private var kpiStrip: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: PlumeMetrics.space2) {
                kpiCard(l("footprint.kpi.services"), "\(summary.totalServices)", sub: nil, icon: "globe", tint: palette.accentPrimary)
                kpiCard(
                    l("footprint.kpi.aliases"), "\(summary.uniqueAliases)",
                    sub: summary.plusAliasCount > 0 ? lf("footprint.kpi.plus_aliases", Int64(summary.plusAliasCount)) : nil,
                    icon: "at", tint: palette.accentAi
                )
                kpiCard(l("footprint.kpi.security"), "\(summary.withSecurityCount)", sub: nil, icon: "lock.shield.fill", tint: palette.accentSuccess)
                kpiCard(
                    l("footprint.kpi.action_needed"), "\(summary.pendingActionCount)", sub: nil,
                    icon: "arrow.triangle.2.circlepath",
                    tint: summary.pendingActionCount > 0 ? palette.accentWarning : palette.inkSecondary
                )
            }

            if summary.totalServices > 0 {
                let pct = Int64((summary.completionRatio * 100).rounded())
                HStack(spacing: 10) {
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(palette.surfaceSubtle)
                            Capsule()
                                .fill(pct >= 100 ? palette.accentSuccess : palette.accentPrimary)
                                .frame(width: max(4, geo.size.width * CGFloat(summary.completionRatio)))
                        }
                    }
                    .frame(height: 5)

                    Text(lf("footprint.kpi.progress", Int64(summary.reviewedCount), Int64(summary.totalServices), pct))
                        .plumeFont(PlumeTypography.timestamp)
                        .monospacedDigit()
                        .foregroundStyle(palette.inkSecondary)
                        .fixedSize(horizontal: true, vertical: false)
                }
            }
        }
    }

    private func kpiCard(_ title: String, _ value: String, sub: String?, icon: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(tint)
                Text(title).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(value)
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(palette.inkPrimary)
                if let sub {
                    Text(sub).plumeFont(PlumeTypography.timestamp).foregroundStyle(tint).lineLimit(1)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(roundedPill(radius: PlumeMetrics.radiusSm, fill: palette.surfaceCard, border: palette.borderSubtle))
    }

    // MARK: - Controls

    private var controlsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: PlumeMetrics.space2 + 2) {
                statusSegmentedControl
                searchField
            }
            if viewMode == .byService {
                categoryCapsulesRow
            } else {
                aliasFilterRow
            }
        }
    }

    private var statusSegmentedControl: some View {
        HStack(spacing: 3) {
            ForEach(StatusTab.allCases) { tab in
                let isSelected = selectedStatusTab == tab
                let count: Int = switch tab {
                case .all: summary.totalServices
                case .unreviewed: summary.unreviewedCount
                case .keep: summary.keepCount
                case .migrate: summary.migrateCount
                case .close: summary.closeCount
                }
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { selectedStatusTab = tab }
                } label: {
                    Text("\(l("footprint.status.\(tab.rawValue)")) (\(count))")
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(isSelected ? .semibold : .medium)
                        .monospacedDigit()
                        .foregroundStyle(isSelected ? palette.inkPrimary : palette.inkSecondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(isSelected ? palette.surfaceCardElevated : Color.clear))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).strokeBorder(isSelected ? palette.borderSubtle : Color.clear, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .fixedSize(horizontal: true, vertical: false)
            }
        }
        .padding(3)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
    }

    private var searchField: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").font(.system(size: 11.5, weight: .medium)).foregroundStyle(palette.inkTertiary)
            TextField(l("footprint.search.placeholder"), text: $searchQuery)
                .textFieldStyle(.plain)
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkPrimary)
            if !searchQuery.isEmpty {
                Button { searchQuery = "" } label: {
                    Image(systemName: "xmark.circle.fill").font(.system(size: 12)).foregroundStyle(palette.inkTertiary)
                }
                .buttonStyle(.plain)
                .help(l("footprint.search.clear"))
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(roundedPill(radius: PlumeMetrics.radiusSm, fill: palette.surfaceCard, border: palette.borderSubtle))
    }

    private var categoryCapsulesRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                filterCapsule(l("footprint.category.all"), icon: "square.grid.2x2", count: effectiveRecords.count, isSelected: selectedCategory == nil) {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { selectedCategory = nil }
                }
                ForEach(ServiceCategory.allCases) { category in
                    let count = effectiveRecords.filter { $0.category == category }.count
                    if count > 0 || selectedCategory == category {
                        filterCapsule(category.localizedTitle(localeCode: localeCode), icon: category.systemImage, count: count, isSelected: selectedCategory == category) {
                            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                                selectedCategory = (selectedCategory == category) ? nil : category
                            }
                        }
                    }
                }
            }
        }
    }

    private var aliasFilterRow: some View {
        HStack(spacing: 8) {
            Button {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { showPlusAliasesOnly.toggle() }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: showPlusAliasesOnly ? "checkmark.square.fill" : "square")
                        .font(.system(size: 11.5, weight: .semibold))
                    Text(l("footprint.filter.plus_only")).plumeFont(PlumeTypography.caption)
                }
                .foregroundStyle(showPlusAliasesOnly ? palette.accentPrimary : palette.inkSecondary)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(
                    Capsule().fill(showPlusAliasesOnly ? palette.accentPrimarySoft : palette.surfaceCard)
                        .overlay(Capsule().strokeBorder(showPlusAliasesOnly ? palette.accentPrimary.opacity(0.35) : palette.borderSubtle, lineWidth: 1))
                )
            }
            .buttonStyle(.plain)
            Spacer()
        }
    }

    private func filterCapsule(_ title: String, icon: String, count: Int, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 10.5, weight: .semibold))
                Text(title).plumeFont(PlumeTypography.caption).fontWeight(isSelected ? .semibold : .medium)
                Text("\(count)").plumeFont(PlumeTypography.timestamp).monospacedDigit().opacity(0.75)
            }
            .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkSecondary)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(
                Capsule().fill(isSelected ? palette.accentPrimarySoft : palette.surfaceCard)
                    .overlay(Capsule().strokeBorder(isSelected ? palette.accentPrimary.opacity(0.35) : palette.borderSubtle, lineWidth: 1))
            )
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
        .fixedSize(horizontal: true, vertical: false)
    }

    // MARK: - Content Body

    @ViewBuilder
    private var contentBody: some View {
        if effectiveRecords.isEmpty {
            emptyState(icon: "person.badge.key", title: l("footprint.empty.title"), desc: l("footprint.empty.desc"))
        } else if (viewMode == .byService && filteredRecords.isEmpty) || (viewMode == .byAlias && aliasBuckets.isEmpty) {
            emptyState(icon: "line.3.horizontal.decrease.circle", title: l("footprint.empty.filtered_title"), desc: l("footprint.empty.filtered_desc"))
        } else {
            ScrollView {
                LazyVStack(spacing: 10) {
                    if viewMode == .byService {
                        ForEach(filteredRecords) { serviceRowCard($0) }
                    } else {
                        ForEach(aliasBuckets) { aliasBucketCard($0) }
                    }
                }
                .padding(.horizontal, PlumeMetrics.space4)
                .padding(.vertical, 12)
            }
        }
    }

    private func serviceRowCard(_ record: ServiceAccountRecord) -> some View {
        let primaryAlias = record.aliasesUsed.first
        return VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .top, spacing: 10) {
                serviceMonogram(record)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 7) {
                        Text(record.displayName).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary).lineLimit(1)
                        Text(record.serviceDomain).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary).lineLimit(1)
                        badgePill(text: record.category.localizedTitle(localeCode: localeCode), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
                        if record.securitySignalCount > 0 {
                            badgePill(text: lf("footprint.row.security_count", Int64(record.securitySignalCount)), fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
                        }
                        if record.hasPasswordResetSignal {
                            badgePill(text: l("footprint.row.password_reset"), fg: palette.accentWarning, bg: palette.accentWarningSoft)
                        }
                        Spacer(minLength: 4)
                        Text(relativeDate(ts: record.lastActivityTs))
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkTertiary)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    Text(record.latestSubject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? l("footprint.row.no_subject") : record.latestSubject)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)
                }
            }

            HStack(spacing: 6) {
                if record.aliasesUsed.isEmpty {
                    Text(l("footprint.row.no_alias")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                } else {
                    ForEach(record.aliasesUsed, id: \.self) { alias in
                        let parsed = ServiceFootprintEngine.parseEmailAlias(alias)
                        HStack(spacing: 4) {
                            Image(systemName: parsed.isPlusAlias ? "plus.circle.fill" : "envelope.fill").font(.system(size: 9.5, weight: .semibold))
                            Text(alias).plumeFont(PlumeTypography.timestamp).lineLimit(1)
                        }
                        .foregroundStyle(parsed.isPlusAlias ? palette.accentPrimary : palette.inkPrimary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(parsed.isPlusAlias ? palette.accentPrimarySoft : palette.surfaceSubtle))
                    }
                }
                Spacer(minLength: 8)
                statusPickerRow(for: record)
            }

            HStack(spacing: 8) {
                Text(lf("footprint.row.emails_count", Int64(record.emailCount))).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                if record.hasWelcomeSignal {
                    Text("· \(l("footprint.row.welcome_signal"))").plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                }
                Spacer()
                if let primaryAlias {
                    let isCopied = copiedTag == "alias:\(record.serviceDomain)"
                    Button {
                        copyText(primaryAlias, tag: "alias:\(record.serviceDomain)", feedback: lf("footprint.feedback.copied_alias", primaryAlias))
                    } label: {
                        Label(isCopied ? l("footprint.row.copied_alias") : l("footprint.row.copy_alias"), systemImage: isCopied ? "checkmark" : "doc.on.doc")
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                }
                if !record.latestMessageId.isEmpty {
                    Button { openMessage(id: record.latestMessageId) } label: {
                        Label(l("footprint.row.open_email"), systemImage: "arrow.up.right.square")
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                }
            }
        }
        .padding(12)
        .background(roundedPill(radius: PlumeMetrics.radiusMd, fill: palette.surfaceCard, border: palette.borderSubtle))
    }

    private func aliasBucketCard(_ bucket: AliasExposureBucket) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: bucket.isPlusAlias ? "plus.app.fill" : "at.circle.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(bucket.isPlusAlias ? palette.accentPrimary : palette.accentAi)
                Text(bucket.aliasEmail).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary).lineLimit(1)

                if let tag = bucket.plusTag {
                    badgePill(text: lf("footprint.alias.plus_badge", tag), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                } else {
                    badgePill(text: l("footprint.alias.primary_badge"), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
                }
                badgePill(text: lf("footprint.alias.service_count", Int64(bucket.serviceCount)), fg: palette.inkPrimary, bg: palette.surfaceSubtle)
                if bucket.serviceCount >= 3 {
                    badgePill(text: lf("footprint.alias.concentration_risk", 3), fg: palette.accentWarning, bg: palette.accentWarningSoft)
                }

                Spacer(minLength: 8)
                Button {
                    let md = ServiceFootprintEngine.exportMarkdownChecklist(bucket.services, localeCode: localeCode)
                    copyText(md, tag: "bucket:\(bucket.aliasEmail)", feedback: lf("footprint.feedback.copied_alias_plan", bucket.aliasEmail, Int64(bucket.serviceCount)))
                } label: {
                    Label(l("footprint.alias.copy_checklist"), systemImage: "checklist")
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }

            if bucket.pendingActionCount > 0 {
                Text(lf("footprint.alias.pending_actions", Int64(bucket.pendingActionCount)))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.accentWarning)
            }

            VStack(spacing: 6) {
                ForEach(bucket.services) { rec in
                    HStack(spacing: 8) {
                        Text(rec.displayName).plumeFont(PlumeTypography.callout).fontWeight(.medium).foregroundStyle(palette.inkPrimary)
                        Text(rec.serviceDomain).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                        badgePill(text: rec.category.localizedTitle(localeCode: localeCode), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
                        Spacer()
                        statusPickerRow(for: rec)
                        if !rec.latestMessageId.isEmpty {
                            Button { openMessage(id: rec.latestMessageId) } label: {
                                Image(systemName: "arrow.up.right.square").font(.system(size: 12, weight: .semibold)).foregroundStyle(palette.accentPrimary)
                            }
                            .buttonStyle(.plain)
                            .help(l("footprint.row.open_email"))
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle.opacity(0.65)))
                }
            }
        }
        .padding(12)
        .background(roundedPill(radius: PlumeMetrics.radiusMd, fill: palette.surfaceCard, border: palette.borderSubtle))
    }

    private func statusPickerRow(for record: ServiceAccountRecord) -> some View {
        let activeTone = statusColors(record.migrationStatus)
        return HStack(spacing: 3) {
            ForEach(ServiceMigrationStatus.allCases) { status in
                let isSelected = record.migrationStatus == status
                Button { updateStatus(status, for: record.serviceDomain) } label: {
                    Text(status.localizedTitle(localeCode: localeCode))
                        .font(.system(size: 10.5, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(isSelected ? activeTone.fg : palette.inkSecondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(isSelected ? activeTone.bg : Color.clear))
                }
                .buttonStyle(.plain)
                .fixedSize(horizontal: true, vertical: false)
            }
        }
        .padding(2)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
    }

    private func serviceMonogram(_ record: ServiceAccountRecord) -> some View {
        let initial = String(record.displayName.prefix(1)).uppercased()
        return ZStack {
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentPrimarySoft)
            Text(initial.isEmpty ? "S" : initial)
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundStyle(palette.accentPrimary)
        }
        .frame(width: 30, height: 30)
    }

    private func emptyState(icon: String, title: String, desc: String) -> some View {
        VStack(spacing: PlumeMetrics.space3) {
            Spacer()
            ZStack {
                Circle().fill(palette.surfaceSubtle).frame(width: 52, height: 52)
                Image(systemName: icon).font(.system(size: 21, weight: .medium)).foregroundStyle(palette.inkSecondary)
            }
            Text(title).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
            Text(desc).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).frame(maxWidth: 420)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(PlumeMetrics.space5)
    }

    // MARK: - Footer

    private var footerBar: some View {
        HStack(spacing: 10) {
            if let feedbackMessage {
                HStack(spacing: 6) {
                    Image(systemName: feedbackIsError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(feedbackIsError ? palette.accentDanger : palette.accentSuccess)
                    Text(feedbackMessage).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary).lineLimit(1)
                }
            } else {
                Text(
                    viewMode == .byService
                        ? lf("footprint.footer.showing", Int64(filteredRecords.count), Int64(effectiveRecords.count))
                        : lf("footprint.footer.showing_aliases", Int64(aliasBuckets.count), Int64(summary.uniqueAliases))
                )
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)
            }

            Spacer(minLength: 8)
            Button { copyMarkdownChecklist() } label: {
                Label(l("footprint.action.copy_markdown"), systemImage: "doc.on.doc")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))

            Button { exportCSVReport() } label: {
                Label(l("footprint.action.export_csv"), systemImage: "tablecells")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, 10)
        .background(palette.canvasList)
    }

    // MARK: - Actions

    private func updateStatus(_ status: ServiceMigrationStatus, for domain: String) {
        footprintStore.setStatus(status, for: domain)
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { statusOverrides = footprintStore.allStatuses() }
    }

    private func openMessage(id: String) {
        let targetId = store.messages.contains(where: { $0.id == id }) ? id : (store.messages.first?.id ?? id)
        store.openMessageInInbox(id: targetId)
        bringMainMailboxWindowForward()
    }

    private func bringMainMailboxWindowForward() {
        #if canImport(AppKit)
        guard !NSApp.windows.isEmpty else { return }
        if let mainWindow = NSApp.windows.first(where: {
            let rawId = $0.identifier?.rawValue ?? ""
            return rawId == "main" || rawId.hasPrefix("main-")
        }) {
            mainWindow.makeKeyAndOrderFront(nil)
            return
        }
        if let fallback = NSApp.windows.first(where: {
            let rawId = $0.identifier?.rawValue ?? ""
            return $0.isVisible && !rawId.contains("settings") && $0 !== NSApp.keyWindow
        }) {
            fallback.makeKeyAndOrderFront(nil)
        }
        #endif
    }

    private func copyText(_ text: String, tag: String, feedback: String) {
        #if canImport(AppKit)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        #endif
        copiedTag = tag
        showFeedback(feedback, isError: false)
    }

    private func copyMarkdownChecklist() {
        let target = filteredRecords
        guard !target.isEmpty else {
            showFeedback(l("footprint.feedback.empty_export"), isError: true)
            return
        }
        let md = ServiceFootprintEngine.exportMarkdownChecklist(target, localeCode: localeCode)
        copyText(md, tag: "markdown", feedback: lf("footprint.feedback.copied_markdown", Int64(target.count)))
    }

    private func exportCSVReport() {
        let target = filteredRecords
        guard !target.isEmpty else {
            showFeedback(l("footprint.feedback.empty_export"), isError: true)
            return
        }
        #if canImport(AppKit)
        let panel = NSSavePanel()
        panel.title = l("footprint.export.csv_title")
        panel.canCreateDirectories = true
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.nameFieldStringValue = l("footprint.export.csv_filename")
        guard panel.runModal() == .OK, let destURL = panel.url else { return }

        do {
            let csv = ServiceFootprintEngine.exportCSV(target, includeUTF8BOM: true)
            try Data(csv.utf8).write(to: destURL, options: .atomic)
            showFeedback(lf("footprint.feedback.exported_csv", Int64(target.count), destURL.lastPathComponent), isError: false)
        } catch {
            showFeedback(lf("footprint.feedback.export_failed", error.localizedDescription), isError: true)
        }
        #endif
    }

    private func showFeedback(_ message: String, isError: Bool) {
        feedbackMessage = message
        feedbackIsError = isError
        feedbackResetTask?.cancel()
        feedbackResetTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(2.8))
            guard !Task.isCancelled else { return }
            feedbackMessage = nil
            copiedTag = nil
        }
    }

    // MARK: - Formatting & Styling Helpers

    private var hairlineDivider: some View { Rectangle().fill(palette.borderSubtle).frame(height: 1) }

    private func badgePill(text: String, fg: Color, bg: Color) -> some View {
        Text(text).font(.system(size: 10, weight: .semibold)).lineLimit(1)
            .foregroundStyle(fg).padding(.horizontal, 6).padding(.vertical, 2)
            .background(Capsule().fill(bg)).fixedSize(horizontal: true, vertical: false)
    }

    private func roundedPill(radius: CGFloat, fill: Color, border: Color) -> some View {
        PlumeMetrics.roundedShape(radius).fill(fill)
            .overlay(PlumeMetrics.roundedShape(radius).strokeBorder(border, lineWidth: 1))
    }

    private func statusColors(_ status: ServiceMigrationStatus) -> (fg: Color, bg: Color) {
        switch status {
        case .unreviewed: (palette.inkSecondary, palette.surfaceSubtle)
        case .keep: (palette.accentSuccess, palette.accentSuccessSoft)
        case .migrate: (palette.accentWarning, palette.accentWarningSoft)
        case .close: (palette.accentDanger, palette.accentDangerSoft)
        }
    }

    private func relativeDate(ts: Int64) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = store.effectiveLocale
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: Date(timeIntervalSince1970: TimeInterval(ts)), relativeTo: Date())
    }

    private func l(_ key: String) -> String { ServiceFootprintL10n.string(key, localeCode: localeCode) }
    private func lf(_ key: String, _ args: CVarArg...) -> String { ServiceFootprintL10n.formatArgs(key, localeCode: localeCode, arguments: args) }
}
