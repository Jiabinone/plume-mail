import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeTriageKit
import SwiftUI

extension MultiSelectAiBatchCardView {
    private static let maxDrawerBodyChars: Int = 4_000

    func toggleComparisonDrawer(for messageId: String) {
        let isCurrentlyExpanded = expandedComparisonIds.contains(messageId)
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            if isCurrentlyExpanded {
                expandedComparisonIds.remove(messageId)
            } else {
                expandedComparisonIds.insert(messageId)
            }
        }
        if !isCurrentlyExpanded {
            loadLocalBodyIfNeeded(for: messageId)
        }
    }

    func loadLocalBodyIfNeeded(for messageId: String) {
        guard loadedBodyByMessageId[messageId] == nil,
              !loadingBodyIds.contains(messageId) else {
            return
        }
        loadingBodyIds.insert(messageId)
        let client = store.client
        let fingerprint = selectionFingerprint
        let fallbackSnippet = messageById[messageId]?.snippet ?? ""

        Task { @MainActor in
            let detail = try? await client.readMessage(id: messageId, allowRemote: false)
            loadingBodyIds.remove(messageId)
            guard self.selectionFingerprint == fingerprint else { return }
            loadedBodyByMessageId[messageId] = Self.extractComparisonOriginalBody(
                detail: detail,
                fallbackSnippet: fallbackSnippet
            )
        }
    }

    static func extractComparisonOriginalBody(
        detail: MessageDetail?,
        fallbackSnippet: String
    ) -> String {
        let candidate: String
        if let detail {
            let paragraphs = EmailTranslationHelper.extractParagraphs(
                textBody: detail.textBody,
                fallbackHTML: detail.htmlBody
            )
            let joined = paragraphs.joined(separator: "\n\n").trimmingCharacters(in: .whitespacesAndNewlines)
            if !joined.isEmpty {
                candidate = joined
            } else {
                let detailSnippet = detail.summary.snippet.trimmingCharacters(in: .whitespacesAndNewlines)
                candidate = detailSnippet.isEmpty
                    ? fallbackSnippet.trimmingCharacters(in: .whitespacesAndNewlines)
                    : detailSnippet
            }
        } else {
            candidate = fallbackSnippet.trimmingCharacters(in: .whitespacesAndNewlines)
        }

        if candidate.count > maxDrawerBodyChars {
            return String(candidate.prefix(maxDrawerBodyChars)) + "…"
        }
        return candidate
    }

    func comparisonBodyDrawer(for row: MultiSelectAiFactRow) -> some View {
        let isLoading = loadingBodyIds.contains(row.messageId)
        let originalBody = loadedBodyByMessageId[row.messageId] ?? ""
        let hasOriginalBody = !originalBody.isEmpty
        let isCopied = copiedOriginalMessageId == row.messageId

        return VStack(alignment: .leading, spacing: 8) {
            Rectangle()
                .fill(palette.borderSubtle)
                .frame(height: 1)

            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 10) {
                    originalMessagePane(
                        row: row,
                        isLoading: isLoading,
                        originalBody: originalBody
                    )
                    .frame(maxWidth: .infinity, alignment: .topLeading)

                    aiTranslatedSummaryPane(row: row)
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                }
                .frame(minWidth: 460)

                VStack(alignment: .leading, spacing: 8) {
                    originalMessagePane(
                        row: row,
                        isLoading: isLoading,
                        originalBody: originalBody
                    )
                    aiTranslatedSummaryPane(row: row)
                }
            }

            HStack(spacing: 8) {
                PlumeSubtlePillButton(
                    title: l(isCopied ? "batch.ai.drawer.copied_original" : "batch.ai.drawer.copy_original"),
                    systemImage: isCopied ? "checkmark" : "doc.on.doc",
                    prominentTint: isCopied ? palette.accentSuccess : nil,
                    isDisabled: isLoading || !hasOriginalBody
                ) {
                    copyOriginalBody(originalBody, messageId: row.messageId)
                }

                Spacer(minLength: 8)

                PlumeSubtlePillButton(
                    title: l("batch.ai.drawer.open_email"),
                    systemImage: "arrow.up.right.square",
                    prominentTint: palette.accentPrimary
                ) {
                    Task { await store.openMessageById(row.messageId) }
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.bottom, 10)
        .background(palette.surfaceCard.opacity(0.65))
    }

    private func originalMessagePane(
        row: MultiSelectAiFactRow,
        isLoading: Bool,
        originalBody: String
    ) -> some View {
        let paneShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        let langBadge = MultiSelectAiBatchEngine.normalizedLanguageBadge(row.detectedLanguage)

        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                Image(systemName: "doc.text")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(palette.inkSecondary)
                Text(l("batch.ai.drawer.original_header"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkSecondary)
                Spacer(minLength: 4)
                Text(langBadge)
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundStyle(palette.accentPrimary)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(Capsule().fill(palette.accentPrimarySoft))
            }

            if isLoading {
                HStack(spacing: 6) {
                    ProgressView()
                        .controlSize(.mini)
                    Text(l("batch.ai.drawer.loading"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkTertiary)
                }
                .frame(maxWidth: .infinity, minHeight: 54, alignment: .leading)
            } else if originalBody.isEmpty {
                Text(l("batch.ai.drawer.empty_body"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkTertiary)
                    .frame(maxWidth: .infinity, minHeight: 40, alignment: .topLeading)
            } else {
                ScrollView {
                    Text(originalBody)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkPrimary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: 160)
            }
        }
        .padding(8)
        .background(paneShape.fill(palette.surfaceSubtle))
        .overlay(paneShape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func aiTranslatedSummaryPane(row: MultiSelectAiFactRow) -> some View {
        let paneShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        let summaryText = row.translatedSummary.trimmingCharacters(in: .whitespacesAndNewlines)

        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                Image(systemName: "sparkles")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
                Text(l("batch.ai.drawer.ai_header"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkSecondary)
                Spacer(minLength: 4)
            }

            if !row.keyValue.isEmpty && row.keyValue != "—" {
                HStack(spacing: 5) {
                    Text(l("batch.ai.drawer.key_value_label"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkTertiary)
                    Text(row.keyValue)
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.accentAi)
                        .lineLimit(2)
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .fill(palette.accentAiSoft)
                )
            }

            ScrollView {
                Text(summaryText.isEmpty ? row.topic : summaryText)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkPrimary)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: 160)
        }
        .padding(8)
        .background(paneShape.fill(palette.accentAiSoft.opacity(0.45)))
        .overlay(paneShape.strokeBorder(palette.accentAi.opacity(0.22), lineWidth: 1))
    }

    private func copyOriginalBody(_ text: String, messageId: String) {
        guard !text.isEmpty else { return }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)

        copiedOriginalResetTask?.cancel()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            copiedOriginalMessageId = messageId
        }
        copiedOriginalResetTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                if copiedOriginalMessageId == messageId {
                    copiedOriginalMessageId = nil
                }
            }
        }
    }
}
