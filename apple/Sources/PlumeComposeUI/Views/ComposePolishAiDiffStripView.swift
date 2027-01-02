import PlumeAppCore
import PlumeComposeKit
import PlumeModels
import SwiftUI

/// Reusable Atelier inline Diff & Fact-Guard card strip shared by `polishPreviewPanel`
/// and `ComposePolishAiStudioSheetView`.
package struct ComposePolishAiDiffStripView: View {
    package let originalText: String
    package let polishedText: String
    package let originalSubject: String?
    package let polishedSubject: String?
    package let precomputedFactReport: ComposePolishFactCheckReport?
    package let precomputedWordDelta: Int?
    package let isStreaming: Bool
    package let maxBodyHeight: CGFloat?
    package let localeCode: String
    package let externalMode: Binding<ComposePolishInlineDisplayMode>?

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var internalMode: ComposePolishInlineDisplayMode
    @State private var showFactDetails: Bool = false

    package init(
        originalText: String,
        polishedText: String,
        originalSubject: String? = nil,
        polishedSubject: String? = nil,
        precomputedFactReport: ComposePolishFactCheckReport? = nil,
        precomputedWordDelta: Int? = nil,
        isStreaming: Bool = false,
        maxBodyHeight: CGFloat? = 148,
        initialMode: ComposePolishInlineDisplayMode = .clean,
        mode: Binding<ComposePolishInlineDisplayMode>? = nil,
        localeCode: String
    ) {
        self.originalText = originalText
        self.polishedText = polishedText
        self.originalSubject = originalSubject
        self.polishedSubject = polishedSubject
        self.precomputedFactReport = precomputedFactReport
        self.precomputedWordDelta = precomputedWordDelta
        self.isStreaming = isStreaming
        self.maxBodyHeight = maxBodyHeight
        self.externalMode = mode
        self.localeCode = localeCode
        _internalMode = State(initialValue: initialMode)
    }

    private var activeMode: ComposePolishInlineDisplayMode {
        if isStreaming {
            return .clean
        }
        return externalMode?.wrappedValue ?? internalMode
    }

    private func setMode(_ next: ComposePolishInlineDisplayMode) {
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            if let externalMode {
                externalMode.wrappedValue = next
            } else {
                internalMode = next
            }
        }
    }

    private var factReport: ComposePolishFactCheckReport {
        if let precomputedFactReport {
            return precomputedFactReport
        }
        let origCombined = [originalSubject, originalText]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
        let polCombined = [polishedSubject, polishedText]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
        return ComposePolishAiEngine.auditFacts(original: origCombined, polished: polCombined)
    }

    private var wordDelta: Int {
        if let precomputedWordDelta {
            return precomputedWordDelta
        }
        return ComposePolishAiEngine.wordDeltaPercent(original: originalText, polished: polishedText)
    }

    private var diffSegments: [ComposePolishDiffSegment] {
        guard activeMode == .diff, !isStreaming else { return [] }
        return ComposePolishAiEngine.computeDiff(original: originalText, polished: polishedText)
    }

    private func l(_ key: String) -> String {
        ComposePolishAiL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        ComposePolishAiL10n.formatArgs(key, localeCode: localeCode, arguments: args)
    }

    package var body: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space1 + 2) {
            headerControlsRow

            if showFactDetails && !isStreaming && !factReport.items.isEmpty {
                factDetailCallout
            }

            bodyTextBox
        }
    }

    private var headerControlsRow: some View {
        HStack(spacing: PlumeMetrics.space2) {
            modeSwitcher

            if isStreaming {
                Text(l("polish_studio.diff.streaming_hint"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                    .lineLimit(1)
            } else {
                factGuardBadge
                wordDeltaBadge
            }

            Spacer(minLength: 0)
        }
    }

    private var modeSwitcher: some View {
        HStack(spacing: 2) {
            ForEach(ComposePolishInlineDisplayMode.allCases) { item in
                let isSelected = activeMode == item
                let title = item == .clean
                    ? l("polish_studio.diff.mode.clean")
                    : l("polish_studio.diff.mode.diff")
                Button {
                    setMode(item)
                } label: {
                    Text(title)
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(isSelected ? .semibold : .medium)
                        .foregroundStyle(
                            isStreaming && item == .diff
                                ? palette.inkTertiary
                                : (isSelected ? palette.inkPrimary : palette.inkSecondary)
                        )
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1)
                                .fill(isSelected ? palette.surfaceCard : Color.clear)
                        )
                        .shadow(
                            color: isSelected ? Color.black.opacity(palette.isDark ? 0.25 : 0.06) : .clear,
                            radius: 1,
                            y: 0.5
                        )
                }
                .buttonStyle(.plain)
                .disabled(isStreaming && item == .diff)
                .focusEffectDisabled()
            }
        }
        .padding(2)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .fill(palette.surfaceSubtle)
        )
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .strokeBorder(palette.borderSubtle, lineWidth: 1)
        )
    }

    private var factGuardBadge: some View {
        let isClean = factReport.isClean
        let fg = isClean ? palette.accentSuccess : palette.accentWarning
        let bg = isClean ? palette.accentSuccessSoft : palette.accentWarningSoft
        let icon = isClean ? "checkmark.shield.fill" : "exclamationmark.triangle.fill"

        let text: String
        if isClean {
            text = factReport.totalCount > 0
                ? lf("polish_studio.fact_guard.all_preserved", Int64(factReport.totalCount))
                : l("polish_studio.fact_guard.clean_none")
        } else {
            text = lf("polish_studio.fact_guard.warning_fmt", Int64(factReport.missingTokens.count))
        }

        return Button {
            guard !factReport.items.isEmpty else { return }
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                showFactDetails.toggle()
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 10, weight: .semibold))
                Text(text)
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .lineLimit(1)
                if !factReport.items.isEmpty {
                    Image(systemName: showFactDetails ? "chevron.up" : "chevron.down")
                        .font(.system(size: 8.5, weight: .semibold))
                }
            }
            .foregroundStyle(fg)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(bg))
            .overlay(Capsule().strokeBorder(fg.opacity(0.28), lineWidth: 1))
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
    }

    private var wordDeltaBadge: some View {
        let label: String
        let fg: Color
        let bg: Color
        if wordDelta == 0 {
            label = l("polish_studio.diff.delta.even")
            fg = palette.inkSecondary
            bg = palette.surfaceSubtle
        } else if wordDelta < 0 {
            label = lf("polish_studio.diff.delta.fmt", "", Int64(wordDelta))
            fg = palette.accentPrimary
            bg = palette.accentPrimarySoft
        } else {
            label = lf("polish_studio.diff.delta.fmt", "+", Int64(wordDelta))
            fg = palette.inkSecondary
            bg = palette.surfaceSubtle
        }

        return Text(label)
            .plumeFont(PlumeTypography.timestamp)
            .fontWeight(.medium)
            .foregroundStyle(fg)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(Capsule().fill(bg))
    }

    private var factDetailCallout: some View {
        let missingItems = factReport.items.filter { !$0.isPreserved }
        let itemsToShow = missingItems.isEmpty ? factReport.items : missingItems
        let headerKey = missingItems.isEmpty
            ? "polish_studio.fact_guard.preserved_detail"
            : "polish_studio.fact_guard.missing_detail"
        let tint = missingItems.isEmpty ? palette.accentSuccess : palette.accentWarning
        let bg = missingItems.isEmpty ? palette.accentSuccessSoft : palette.accentWarningSoft

        return VStack(alignment: .leading, spacing: PlumeMetrics.space1) {
            Text(l(headerKey))
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .foregroundStyle(tint)

            PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 5) {
                ForEach(itemsToShow) { item in
                    HStack(spacing: 4) {
                        Text(item.kind.localizedTitle(localeCode: localeCode))
                            .foregroundStyle(palette.inkSecondary)
                        Text(item.token)
                            .fontWeight(.semibold)
                            .foregroundStyle(item.isPreserved ? palette.accentSuccess : palette.accentWarning)
                    }
                    .plumeFont(PlumeTypography.timestamp)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2.5)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1)
                            .fill(palette.surfaceCard)
                    )
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1)
                            .strokeBorder(tint.opacity(0.28), lineWidth: 1)
                    )
                }
            }
        }
        .padding(.horizontal, PlumeMetrics.space2 + 2)
        .padding(.vertical, PlumeMetrics.space2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .fill(bg.opacity(palette.isDark ? 0.45 : 0.72))
        )
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .strokeBorder(tint.opacity(0.26), lineWidth: 1)
        )
    }

    @ViewBuilder
    private var bodyTextBox: some View {
        let contentView = Group {
            if activeMode == .diff {
                Text(buildDiffAttributedString(diffSegments))
                    .plumeFont(PlumeTypography.callout)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                Text(polishedText)
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkPrimary)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }

        Group {
            if let maxBodyHeight {
                ScrollView(.vertical, showsIndicators: true) {
                    contentView
                }
                .frame(maxHeight: maxBodyHeight)
            } else {
                contentView
            }
        }
        .padding(PlumeMetrics.space2 + 2)
        .background(palette.canvasDetail.opacity(palette.isDark ? 0.72 : 0.90))
        .clipShape(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm))
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .strokeBorder(palette.borderSubtle, lineWidth: 1)
        )
    }

    private func buildDiffAttributedString(_ segments: [ComposePolishDiffSegment]) -> AttributedString {
        var result = AttributedString()
        for segment in segments {
            var part = AttributedString(segment.text)
            switch segment {
            case .unchanged:
                part.foregroundColor = palette.inkPrimary
            case .added:
                part.foregroundColor = palette.accentSuccess
                part.backgroundColor = palette.accentSuccessSoft
            case .removed:
                part.foregroundColor = palette.accentDanger
                part.backgroundColor = palette.accentDangerSoft
                part.strikethroughStyle = .single
            }
            result.append(part)
        }
        return result
    }
}
