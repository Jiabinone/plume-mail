import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeReaderKit
import SwiftUI

extension ThreadCopilotSheetView {
    // MARK: - Indexed Nodes & Bounded Local Body Hydration

    var nodes: [ThreadCopilotMessageNode] {
        var detailById = hydratedDetailsById
        if let detail = store.selectedDetail {
            detailById[detail.summary.id] = detail
        }
        return ThreadCopilotEngine.buildNodes(
            messages: store.threadMessages,
            detailById: detailById,
            vipAddresses: vipAddresses
        )
    }

    var hydratedMessageCount: Int {
        var hydratedIds = Set(hydratedDetailsById.keys)
        if let selected = store.selectedDetail {
            hydratedIds.insert(selected.summary.id)
        }
        return nodes.filter { hydratedIds.contains($0.messageId) }.count
    }

    func hydrateThreadBodiesIfNeeded() async {
        if let detail = store.selectedDetail {
            hydratedDetailsById[detail.summary.id] = detail
        }

        let candidates = store.threadMessages
            .filter { hydratedDetailsById[$0.id] == nil }
            .sorted { $0.dateTs > $1.dateTs }
            .prefix(8)

        guard !candidates.isEmpty else { return }
        isHydratingThreadBodies = true
        defer { isHydratingThreadBodies = false }

        for msg in candidates {
            if Task.isCancelled { return }
            if let detail = try? await store.client.readMessage(id: msg.id, allowRemote: false) {
                if Task.isCancelled { return }
                hydratedDetailsById[msg.id] = detail
            }
        }
    }

    // MARK: - Thread Index Strip & Hydration Status

    var threadIndexStrip: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Text(l("thread.copilot.strip.label"))
                .font(.system(size: 10.5, weight: .semibold)).foregroundStyle(palette.inkTertiary)
                .fixedSize(horizontal: true, vertical: false)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(nodes) { node in
                        let isCurrent = node.messageId == currentMessageId
                        Button {
                            jumpToMessage(node.messageId, label: "\(node.shortTag) \(node.compactSenderLabel)")
                        } label: {
                            HStack(spacing: 4) {
                                Text(node.shortTag)
                                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                                    .foregroundStyle(isCurrent ? palette.accentPrimary : palette.accentAi)
                                Text(node.compactSenderLabel)
                                    .font(.system(size: 11, weight: isCurrent ? .semibold : .medium))
                                    .foregroundStyle(isCurrent ? palette.inkPrimary : palette.inkSecondary).lineLimit(1)
                                if node.isVip {
                                    Image(systemName: "crown.fill").font(.system(size: 8.5)).foregroundStyle(palette.accentStar)
                                }
                            }
                            .padding(.horizontal, 8).padding(.vertical, 3.5)
                            .background(Capsule().fill(isCurrent ? palette.surfaceSelection : palette.surfaceCard))
                            .overlay(Capsule().strokeBorder(isCurrent ? palette.surfaceSelectionBorder : palette.borderSubtle, lineWidth: 0.75))
                        }
                        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.95)).focusEffectDisabled()
                        .help(lf("thread.copilot.strip.jump_help", node.shortTag, node.senderName))
                    }
                }
                .padding(.vertical, 2)
            }

            if nodes.count > 1 {
                hydrationStatusPill
            }
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, 7)
        .background(palette.surfaceSubtle.opacity(palette.isDark ? 0.45 : 0.65))
    }

    var hydrationStatusPill: some View {
        HStack(spacing: 5) {
            if isHydratingThreadBodies {
                ProgressView()
                    .controlSize(.mini)
                Text(l("thread.copilot.hydration.loading"))
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(palette.inkSecondary)
            } else {
                Image(systemName: "doc.text.fill")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(palette.accentSuccess)
                Text(lf("thread.copilot.hydration.ready", Int64(hydratedMessageCount), Int64(nodes.count)))
                    .font(.system(size: 10, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(palette.inkSecondary)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(Capsule().fill(palette.surfaceCard))
        .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 0.75))
        .fixedSize(horizontal: true, vertical: false)
    }

    // MARK: - Persistence (`thread_copilot:<threadId>`)

    func loadCachedConversation() async {
        let key = ThreadCopilotEngine.cacheKey(threadId: effectiveThreadId)
        guard !effectiveThreadId.isEmpty else { return }
        if let json = try? await store.client.getTranslationCache(key: key),
           let data = json.data(using: .utf8),
           let cached = try? JSONDecoder().decode(ThreadCopilotThreadCache.self, from: data) {
            turns = cached.turns
            selectedLanguage = ThreadCopilotLanguageOption.from(rawOrLocale: cached.outputLanguage)
        } else {
            selectedLanguage = ThreadCopilotLanguageOption.from(rawOrLocale: store.settings.ai.outputLanguage)
        }
    }

    func persistConversation() {
        let tid = effectiveThreadId
        guard !tid.isEmpty else { return }
        let snapshot = ThreadCopilotThreadCache(threadId: tid, outputLanguage: selectedLanguage.rawValue, turns: turns)
        guard let data = try? JSONEncoder().encode(snapshot), let json = String(data: data, encoding: .utf8) else { return }
        let key = ThreadCopilotEngine.cacheKey(threadId: tid)
        Task { [client = store.client] in try? await client.setTranslationCache(key: key, contentJson: json) }
    }
}
