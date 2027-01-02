import PlumeModels
import PlumeAppCore
import PlumeComposeKit
import SwiftUI

package struct ComposeQuoteCleanerButton: View {
    struct CleanupSnapshot: Equatable {
        let before: String
        let after: String
    }

    @Bindable package var store: AppStore
    package var compact: Bool = false
    package let onMutated: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    @State var showPopover: Bool = false
    @State var showAiCondenserStudio: Bool = false
    @State var selectedAiMode: ComposeQuoteAiMode = .bilingualHandoff
    @State private var options: QuoteCleanupOptions = QuoteCleanupOptions()
    @State var lastCleanupSnapshot: CleanupSnapshot? = nil

    var localeCode: String {
        store.effectiveLocaleCode
    }

    var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }

    private var analysisResult: QuoteCleanupResult {
        ComposeQuoteCleanerEngine.analyze(
            text: store.composeState.body,
            options: options,
            localeCode: localeCode
        )
    }

    var canUndo: Bool {
        guard let snapshot = lastCleanupSnapshot else { return false }
        return snapshot.after == store.composeState.body
    }


    package init(
        store: AppStore,
        compact: Bool = false,
        onMutated: @escaping () -> Void
    ) {
        self.store = store
        self.compact = compact
        self.onMutated = onMutated
    }
    package var body: some View {
        let pillShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
        let findingCount = analysisResult.findings.count
        let hasClutter = analysisResult.hasChanges && findingCount > 0
        let isActive = showPopover
        let helpText = ComposeQuoteCleanerL10n.string("quote_cleaner.toolbar.help", localeCode: localeCode)

        Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                showPopover.toggle()
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "scissors")
                    .font(.system(size: 12, weight: .medium))

                if hasClutter {
                    Text("\(findingCount)")
                        .plumeFont(PlumeTypography.badgeCount)
                        .foregroundStyle(isActive ? palette.accentPrimary : palette.accentWarning)
                        .padding(.horizontal, 4.5)
                        .padding(.vertical, 0.5)
                        .background(
                            Capsule().fill(
                                (isActive ? palette.accentPrimary : palette.accentWarning)
                                    .opacity(palette.isDark ? 0.22 : 0.14)
                            )
                        )
                }
            }
            .foregroundStyle(
                isActive
                    ? palette.accentPrimary
                    : (hasClutter ? palette.accentWarning : palette.inkSecondary)
            )
            .padding(.horizontal, hasClutter ? (compact ? 6 : 7) : (compact ? 7 : 8))
            .padding(.vertical, 6)
            .background(
                pillShape.fill(
                    isActive
                        ? palette.accentPrimarySoft
                        : (hasClutter ? palette.accentWarningSoft : palette.surfaceSubtle)
                )
            )
            .overlay(
                pillShape.strokeBorder(
                    isActive
                        ? palette.accentPrimary.opacity(0.32)
                        : (hasClutter
                            ? palette.accentWarning.opacity(0.34)
                            : palette.borderStrong.opacity(0.72)),
                    lineWidth: 1
                )
            )
            .contentShape(pillShape)
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize()
        .help(helpText)
        .accessibilityLabel(ComposeQuoteCleanerL10n.string("quote_cleaner.toolbar.accessibility", localeCode: localeCode))
        .onChange(of: store.composeState.sessionId) { _, _ in
            lastCleanupSnapshot = nil
        }
        .popover(isPresented: $showPopover, arrowEdge: .top) {
            ComposeQuoteCleanerPopoverView(
                result: analysisResult,
                quoteAiProfile: quoteAiProfile,
                options: $options,
                selectedAiMode: $selectedAiMode,
                localeCode: localeCode,
                canUndo: canUndo,
                hasSnapshotMismatch: lastCleanupSnapshot != nil && !canUndo,
                isDemoActive: isDemoActive,
                onApply: {
                    let result = analysisResult
                    guard result.hasChanges else { return }
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        lastCleanupSnapshot = CleanupSnapshot(
                            before: result.originalText,
                            after: result.cleanedText
                        )
                        store.composeState.body = result.cleanedText
                        onMutated()
                    }
                },
                onUndo: {
                    undoLastCleanupOrCondense()
                },
                onLoadDemoSample: {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        lastCleanupSnapshot = nil
                        store.composeState.body = ComposeQuoteCleanerEngine.demoSampleThreadReply(
                            localeCode: localeCode
                        )
                        onMutated()
                    }
                },
                onLoadDemoMultilingualSample: {
                    loadMultilingualDemoThread()
                },
                onOpenAiStudio: {
                    showPopover = false
                    DispatchQueue.main.async {
                        showAiCondenserStudio = true
                    }
                }
            )
        }
        .sheet(isPresented: $showAiCondenserStudio) {
            aiCondenserStudioSheet
        }
    }
}

struct ComposeQuoteCleanerPopoverView: View {
    let result: QuoteCleanupResult
    let quoteAiProfile: ComposeQuoteChainProfile
    @Binding var options: QuoteCleanupOptions
    @Binding var selectedAiMode: ComposeQuoteAiMode
    let localeCode: String
    let canUndo: Bool
    let hasSnapshotMismatch: Bool
    let isDemoActive: Bool
    let onApply: () -> Void
    let onUndo: () -> Void
    let onLoadDemoSample: () -> Void
    let onLoadDemoMultilingualSample: () -> Void
    let onOpenAiStudio: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private func l(_ key: String) -> String {
        ComposeQuoteCleanerL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        let locale = Locale(identifier: isZh ? "zh_Hans" : "en")
        return String(
            format: ComposeQuoteCleanerL10n.string(key, localeCode: localeCode),
            locale: locale,
            arguments: args
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            headerSection
            optionsCard
            kpiStrip
            findingsSection
            aiCondenserSection
            footerActions
        }
        .padding(PlumeMetrics.space3 + 2)
        .frame(width: 380)
        .background(palette.surfaceCard)
        .presentationBackground(palette.surfaceCard)
    }

    // MARK: - Header

    private var headerSection: some View {
        HStack(alignment: .center, spacing: PlumeMetrics.space2) {
            Image(systemName: "scissors")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(palette.accentPrimary)

            Text(l("quote_cleaner.popover.title"))
                .plumeFont(PlumeTypography.cardTitle)
                .foregroundStyle(palette.inkPrimary)

            Spacer(minLength: 4)

            if options != QuoteCleanupOptions() {
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        options = QuoteCleanupOptions()
                    }
                } label: {
                    Text(l("quote_cleaner.popover.reset"))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.accentPrimary)
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
            } else {
                Text(l("quote_cleaner.popover.local_badge"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2.5)
                    .background(Capsule().fill(palette.surfaceSubtle))
                    .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
        }
    }

    // MARK: - Options Card

    private var optionsCard: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
        return VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack {
                Text(l("quote_cleaner.options.title"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkSecondary)
                Spacer()
            }

            VStack(alignment: .leading, spacing: 6) {
                Toggle(l("quote_cleaner.options.trim_deep_quotes"), isOn: $options.trimDeepQuotes)
                    .toggleStyle(.checkbox)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkPrimary)

                if options.trimDeepQuotes {
                    HStack(spacing: PlumeMetrics.space2) {
                        Text(l("quote_cleaner.options.max_depth"))
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkSecondary)

                        HStack(spacing: 3) {
                            ForEach([1, 2, 3], id: \.self) { depth in
                                let selected = options.maxQuoteDepth == depth
                                Button {
                                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                                        options.maxQuoteDepth = depth
                                    }
                                } label: {
                                    Text(lf("quote_cleaner.options.depth_fmt", Int64(depth)))
                                        .plumeFont(PlumeTypography.timestamp)
                                        .fontWeight(selected ? .semibold : .regular)
                                        .foregroundStyle(selected ? palette.accentPrimary : palette.inkSecondary)
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 2.5)
                                        .background(
                                            PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                                                .fill(selected ? palette.accentPrimarySoft : palette.surfaceCard)
                                        )
                                        .overlay(
                                            PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                                                .strokeBorder(
                                                    selected
                                                        ? palette.accentPrimary.opacity(0.32)
                                                        : palette.borderSubtle,
                                                    lineWidth: 1
                                                )
                                        )
                                }
                                .buttonStyle(.plain)
                                .focusEffectDisabled()
                            }
                        }

                        Spacer(minLength: 4)

                        Toggle(l("quote_cleaner.options.omission_marker"), isOn: $options.insertOmissionMarker)
                            .toggleStyle(.checkbox)
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkSecondary)
                    }
                    .padding(.leading, 18)
                }

                Toggle(l("quote_cleaner.options.strip_disclaimers"), isOn: $options.stripLegalDisclaimers)
                    .toggleStyle(.checkbox)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkPrimary)

                Toggle(l("quote_cleaner.options.strip_mobile_footers"), isOn: $options.stripMobileFooters)
                    .toggleStyle(.checkbox)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkPrimary)

                Toggle(l("quote_cleaner.options.collapse_blank_lines"), isOn: $options.collapseExcessBlankLines)
                    .toggleStyle(.checkbox)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkPrimary)
            }
        }
        .padding(10)
        .background(shape.fill(palette.surfaceSubtle))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - KPI Strip

    @ViewBuilder
    private var kpiStrip: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: result.hasChanges ? "lock.shield" : "checkmark.shield")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(result.hasChanges ? palette.accentPrimary : palette.inkTertiary)

            if result.hasChanges {
                Text(lf("quote_cleaner.kpi.savings_fmt", Int64(result.removedLineCount), Int64(result.removedCharCount)))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .monospacedDigit()
                    .foregroundStyle(palette.inkPrimary)

                Spacer(minLength: 4)

                Text(lf("quote_cleaner.kpi.findings_fmt", Int64(result.findings.count)))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.accentWarning)
            } else {
                Text(l("quote_cleaner.kpi.boundary_protected"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 6.5)
        .background(shape.fill(result.hasChanges ? palette.accentPrimarySoft.opacity(0.65) : palette.surfaceSubtle))
        .overlay(
            shape.strokeBorder(
                result.hasChanges ? palette.accentPrimary.opacity(0.24) : palette.borderSubtle,
                lineWidth: 1
            )
        )
    }

    // MARK: - Findings List / Empty State

    @ViewBuilder
    private var findingsSection: some View {
        if !result.hasQuoteBoundary {
            emptyStateCard(
                icon: "text.quote",
                tint: palette.inkSecondary,
                softBg: palette.surfaceSubtle,
                borderColor: palette.borderSubtle,
                title: l("quote_cleaner.empty.no_quote_title"),
                hint: l("quote_cleaner.empty.no_quote_hint"),
                showDemoButton: isDemoActive
            )
        } else if !result.hasChanges {
            emptyStateCard(
                icon: "checkmark.seal.fill",
                tint: palette.accentSuccess,
                softBg: palette.accentSuccessSoft,
                borderColor: palette.accentSuccess.opacity(palette.isDark ? 0.30 : 0.22),
                title: l("quote_cleaner.empty.already_clean_title"),
                hint: l("quote_cleaner.empty.already_clean_hint"),
                showDemoButton: isDemoActive
            )
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space1 + 2) {
                    ForEach(result.findings) { finding in
                        findingRow(finding)
                    }
                }
            }
            .frame(maxHeight: 150)
        }
    }

    private func emptyStateCard(
        icon: String,
        tint: Color,
        softBg: Color,
        borderColor: Color,
        title: String,
        hint: String,
        showDemoButton: Bool
    ) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
        return VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(alignment: .top, spacing: PlumeMetrics.space2) {
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(tint)
                    .padding(.top, 1)

                VStack(alignment: .leading, spacing: 2.5) {
                    Text(title)
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                    Text(hint)
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            if showDemoButton {
                Button {
                    onLoadDemoSample()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 10.5, weight: .semibold))
                        Text(l("quote_cleaner.action.load_demo"))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.semibold)
                    }
                    .foregroundStyle(palette.accentPrimary)
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
                .help(l("quote_cleaner.action.load_demo_help"))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .background(shape.fill(softBg))
        .overlay(shape.strokeBorder(borderColor, lineWidth: 1))
    }

    private func findingRow(_ finding: QuoteCleanupFinding) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
        let accent = kindAccent(finding.kind)
        let softBg = kindSoftBackground(finding.kind)
        let lineRangeLabel = finding.startLine == finding.endLine
            ? lf("quote_cleaner.finding.line_single_fmt", Int64(finding.startLine))
            : lf("quote_cleaner.finding.line_range_fmt", Int64(finding.startLine), Int64(finding.endLine))

        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: PlumeMetrics.space1 + 2) {
                Text(ComposeQuoteCleanerL10n.findingKindTitle(finding.kind, localeCode: localeCode))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(accent)
                    .padding(.horizontal, 6.5)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(softBg))

                Text(lineRangeLabel)
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)

                Spacer(minLength: 4)

                Text(lf("quote_cleaner.finding.removed_lines_fmt", Int64(finding.removedLineCount)))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.medium)
                    .monospacedDigit()
                    .foregroundStyle(palette.inkSecondary)
            }

            if !finding.preview.isEmpty {
                Text(finding.preview)
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .background(shape.fill(palette.surfaceSubtle))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Footer Actions

    private var footerActions: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Button {
                onUndo()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.uturn.backward")
                        .font(.system(size: 11, weight: .medium))
                    Text(l("quote_cleaner.action.undo"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                        .lineLimit(1)
                }
                .foregroundStyle(canUndo ? palette.inkPrimary : palette.inkTertiary)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .fill(palette.surfaceSubtle)
                )
                .overlay(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .strokeBorder(palette.borderSubtle, lineWidth: 1)
                )
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
            .focusEffectDisabled()
            .disabled(!canUndo)
            .opacity(canUndo ? 1 : 0.5)
            .help(hasSnapshotMismatch ? l("quote_cleaner.action.undo_unavailable_hint") : l("quote_cleaner.action.undo"))

            Spacer(minLength: 4)

            Button {
                onApply()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 11, weight: .semibold))
                    Text(l("quote_cleaner.action.apply"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .lineLimit(1)
                }
                .foregroundStyle(palette.inkOnAccent)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .fill(result.hasChanges ? palette.accentPrimary : palette.accentPrimary.opacity(0.45))
                )
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
            .focusEffectDisabled()
            .disabled(!result.hasChanges)
            .opacity(result.hasChanges ? 1 : 0.55)
        }
    }

    // MARK: - Kind Styling

    private func kindAccent(_ kind: QuoteCleanupFindingKind) -> Color {
        switch kind {
        case .deepQuote: palette.accentPrimary
        case .legalDisclaimer: palette.accentWarning
        case .mobileFooter: palette.accentAi
        case .excessBlankLines: palette.inkSecondary
        }
    }

    private func kindSoftBackground(_ kind: QuoteCleanupFindingKind) -> Color {
        switch kind {
        case .deepQuote: palette.accentPrimarySoft
        case .legalDisclaimer: palette.accentWarningSoft
        case .mobileFooter: palette.accentAiSoft
        case .excessBlankLines: palette.surfaceCard
        }
    }
}
