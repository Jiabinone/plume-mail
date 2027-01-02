import PlumeAppCore
import PlumeModels
import PlumeTriageKit
import SwiftUI

/// Expandable bilingual evidence cards (`[N]` citations with direct Jump-to-Email action)
/// plus Markdown export and Ask Inbox handoff footer actions for `SearchAiAnswerStripView`.
package struct SearchAiAnswerEvidenceView: View {
    package let synthesis: SearchAiAnswerSynthesis
    package let localeCode: String
    package let onJumpToMessage: (String) -> Void
    package let onCopyMarkdown: () -> Void
    package let onContinueInAskInbox: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var isEvidenceExpanded: Bool = false
    @State private var copiedRecently: Bool = false
    @State private var copyResetTask: Task<Void, Never>? = nil

    package init(
        synthesis: SearchAiAnswerSynthesis,
        localeCode: String,
        onJumpToMessage: @escaping (String) -> Void,
        onCopyMarkdown: @escaping () -> Void,
        onContinueInAskInbox: @escaping () -> Void
    ) {
        self.synthesis = synthesis
        self.localeCode = localeCode
        self.onJumpToMessage = onJumpToMessage
        self.onCopyMarkdown = onCopyMarkdown
        self.onContinueInAskInbox = onContinueInAskInbox
    }

    private func t(_ key: String) -> String {
        SearchAiAnswerL10n.string(key, localeCode: localeCode)
    }

    private func tf(_ key: String, _ args: CVarArg...) -> String {
        let pattern = t(key)
        let isZh = localeCode.lowercased().hasPrefix("zh")
        return String(format: pattern, locale: Locale(identifier: isZh ? "zh_Hans" : "en"), arguments: args)
    }

    package var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if !synthesis.evidence.isEmpty {
                evidenceDisclosureBox
            }

            footerActionRow
        }
        .onDisappear {
            copyResetTask?.cancel()
            copyResetTask = nil
        }
    }

    private var evidenceDisclosureBox: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return VStack(alignment: .leading, spacing: 0) {
            Button {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    isEvidenceExpanded.toggle()
                }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "doc.text.magnifyingglass")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(palette.accentPrimary)

                    Text(tf("search_ai.evidence.header", Int64(synthesis.evidence.count)))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)

                    Spacer(minLength: 4)

                    Image(systemName: isEvidenceExpanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5.5)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()
            .help(t(isEvidenceExpanded ? "search_ai.evidence.collapse_help" : "search_ai.evidence.expand_help"))

            if isEvidenceExpanded {
                Rectangle()
                    .fill(palette.borderSubtle)
                    .frame(height: 1)

                ScrollView(.vertical) {
                    VStack(alignment: .leading, spacing: 5) {
                        ForEach(synthesis.evidence) { item in
                            evidenceRow(item)
                        }
                    }
                    .padding(6)
                }
                .frame(minHeight: 96, maxHeight: 168)
                .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
            }
        }
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 0.9))
        .clipShape(shape)
    }

    private func evidenceRow(_ item: SearchAiEvidenceItem) -> some View {
        let rowShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1)
        let jumpHelp = tf("search_ai.action.jump_email_help", Int64(item.index), item.subject)

        return VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 5) {
                Text("[\(item.index)]")
                    .font(.system(size: 9.5, weight: .bold, design: .rounded))
                    .foregroundStyle(palette.accentAi)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(Capsule().fill(palette.accentAiSoft))
                    .fixedSize(horizontal: true, vertical: false)

                Text(item.sender)
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)

                Text(item.detectedLanguage)
                    .font(.system(size: 8.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(palette.inkSecondary)
                    .padding(.horizontal, 4)
                    .padding(.vertical, 0.5)
                    .background(Capsule().fill(palette.surfaceSubtle))
                    .fixedSize(horizontal: true, vertical: false)

                Spacer(minLength: 4)

                Button {
                    onJumpToMessage(item.messageId)
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "arrow.up.right.square")
                            .font(.system(size: 9.5, weight: .semibold))
                        Text(t("search_ai.action.jump_email"))
                            .font(.system(size: 9.5, weight: .semibold))
                            .lineLimit(1)
                    }
                    .foregroundStyle(palette.accentPrimary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(palette.accentPrimarySoft))
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96, pressedOpacity: 0.9))
                .focusEffectDisabled()
                .fixedSize(horizontal: true, vertical: false)
                .help(jumpHelp)
            }

            if !item.subject.isEmpty {
                Text(item.subject)
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            if !item.bilingualTakeaway.isEmpty {
                Text(item.bilingualTakeaway)
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkPrimary.opacity(0.9))
                    .fixedSize(horizontal: false, vertical: true)
                    .lineLimit(3)
            }
        }
        .padding(.horizontal, 7.5)
        .padding(.vertical, 5.5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(rowShape.fill(palette.surfaceSubtle.opacity(palette.isDark ? 0.65 : 0.72)))
        .overlay(rowShape.strokeBorder(palette.borderSubtle, lineWidth: 0.75))
        .contentShape(rowShape)
        .onTapGesture {
            onJumpToMessage(item.messageId)
        }
    }

    private var footerActionRow: some View {
        PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 5) {
            Button {
                onCopyMarkdown()
                copiedRecently = true
                copyResetTask?.cancel()
                copyResetTask = Task { @MainActor in
                    try? await Task.sleep(for: .seconds(1.8))
                    guard !Task.isCancelled else { return }
                    copiedRecently = false
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: copiedRecently ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 9.5, weight: .semibold))
                    Text(t(copiedRecently ? "search_ai.action.copied" : "search_ai.action.copy_markdown"))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .lineLimit(1)
                }
                .foregroundStyle(copiedRecently ? palette.accentSuccess : palette.inkSecondary)
                .padding(.horizontal, 7.5)
                .padding(.vertical, 3)
                .background(
                    Capsule().fill(copiedRecently ? palette.accentSuccessSoft : palette.surfaceCard)
                )
                .overlay(
                    Capsule().strokeBorder(
                        copiedRecently ? palette.accentSuccess.opacity(0.32) : palette.borderSubtle,
                        lineWidth: 0.85
                    )
                )
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96, pressedOpacity: 0.9))
            .focusEffectDisabled()
            .fixedSize(horizontal: true, vertical: false)

            Button {
                onContinueInAskInbox()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "bubble.left.and.sparkles")
                        .font(.system(size: 9.5, weight: .semibold))
                    Text(t("search_ai.action.continue_ask"))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .lineLimit(1)
                }
                .foregroundStyle(palette.accentAi)
                .padding(.horizontal, 7.5)
                .padding(.vertical, 3)
                .background(Capsule().fill(palette.accentAiSoft))
                .overlay(
                    Capsule().strokeBorder(
                        palette.accentAi.opacity(palette.isDark ? 0.34 : 0.24),
                        lineWidth: 0.85
                    )
                )
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96, pressedOpacity: 0.9))
            .focusEffectDisabled()
            .fixedSize(horizontal: true, vertical: false)
        }
    }
}
