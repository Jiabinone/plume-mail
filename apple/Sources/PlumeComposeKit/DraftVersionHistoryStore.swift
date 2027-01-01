import Foundation
import PlumeModels
import Observation

/// Bounded ring-buffer store for per-draft compose snapshot history.
///
/// Stores up to 25 snapshots per draft key and up to 40 draft keys, automatically
/// skips consecutive duplicate `(subject, body)` states, and isolates demo sessions
/// in memory without reading or writing `UserDefaults`.
@MainActor
@Observable
public final class DraftVersionHistoryStore {
    public static let maxSnapshotsPerDraft = 25
    public static let maxDraftKeys = 40
    public static let defaultStorageKey = "plume.compose.draftVersionHistory.v1"

    private struct PersistedPayload: Codable {
        var version: Int = 1
        var buckets: [String: [DraftSnapshot]]
    }

    public private(set) var isDemoMode: Bool
    private var snapshotsByKey: [String: [DraftSnapshot]] = [:]

    @ObservationIgnored private let userDefaults: UserDefaults
    @ObservationIgnored private let storageKey: String

    public init(
        userDefaults: UserDefaults = .standard,
        storageKey: String = DraftVersionHistoryStore.defaultStorageKey,
        isDemoMode: Bool = CommandLine.arguments.contains("--demo")
    ) {
        self.userDefaults = userDefaults
        self.storageKey = storageKey
        self.isDemoMode = isDemoMode
        if !isDemoMode {
            loadFromDefaults()
        }
    }

    public var draftKeyCount: Int {
        snapshotsByKey.count
    }

    public func snapshots(for draftKey: String) -> [DraftSnapshot] {
        snapshotsByKey[draftKey] ?? []
    }

    public func syncDemoMode(_ demoActive: Bool) {
        guard demoActive != isDemoMode else { return }
        isDemoMode = demoActive
        if demoActive {
            snapshotsByKey.removeAll()
        } else {
            loadFromDefaults()
        }
    }

    @discardableResult
    public func saveSnapshot(
        draftKey: String,
        subject: String,
        body: String,
        source: DraftSnapshotSource = .manual,
        label: String? = nil,
        nowTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> DraftSnapshot? {
        let trimmedKey = draftKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedKey.isEmpty else { return nil }
        guard !subject.isEmpty || !body.isEmpty else { return nil }

        var list = snapshotsByKey[trimmedKey] ?? []
        if let newest = list.first, newest.subject == subject && newest.body == body {
            return nil
        }

        let snapshot = DraftSnapshot(
            draftKey: trimmedKey,
            createdAtTs: nowTs,
            subject: subject,
            body: body,
            source: source,
            label: label
        )

        if let insertIdx = list.firstIndex(where: { $0.createdAtTs <= nowTs }) {
            list.insert(snapshot, at: insertIdx)
        } else {
            list.append(snapshot)
        }
        if list.count > Self.maxSnapshotsPerDraft {
            list = Array(list.prefix(Self.maxSnapshotsPerDraft))
        }

        snapshotsByKey[trimmedKey] = list
        enforceDraftKeyCap()
        persistIfNeeded()
        return snapshot
    }

    public func deleteSnapshot(id: UUID, draftKey: String) {
        guard var list = snapshotsByKey[draftKey] else { return }
        let before = list.count
        list.removeAll { $0.id == id }
        guard list.count != before else { return }
        if list.isEmpty {
            snapshotsByKey.removeValue(forKey: draftKey)
        } else {
            snapshotsByKey[draftKey] = list
        }
        persistIfNeeded()
    }

    public func clearSnapshots(for draftKey: String) {
        guard snapshotsByKey.removeValue(forKey: draftKey) != nil else { return }
        persistIfNeeded()
    }

    /// Saves a `.beforeRestore` checkpoint of the current unsaved draft (when non-empty
    /// and distinct from the latest snapshot) and returns the target snapshot's subject/body.
    public func restoreSnapshot(
        _ snapshot: DraftSnapshot,
        currentSubject: String,
        currentBody: String,
        nowTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> (subject: String, body: String, preRestoreSnapshot: DraftSnapshot?) {
        let hasUnsaved = !currentSubject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !currentBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

        let preRestore: DraftSnapshot?
        if hasUnsaved {
            preRestore = saveSnapshot(
                draftKey: snapshot.draftKey,
                subject: currentSubject,
                body: currentBody,
                source: .beforeRestore,
                nowTs: nowTs
            )
        } else {
            preRestore = nil
        }

        return (
            subject: snapshot.subject,
            body: snapshot.body,
            preRestoreSnapshot: preRestore
        )
    }

    /// Migrates snapshots from a temporary session key to a newly assigned persistent draft key.
    public func migrateDraftKey(from oldKey: String, to newKey: String) {
        guard oldKey != newKey,
              let oldSnapshots = snapshotsByKey[oldKey],
              !oldSnapshots.isEmpty else {
            return
        }
        var target = snapshotsByKey[newKey] ?? []
        for snap in oldSnapshots {
            let rebound = DraftSnapshot(
                id: snap.id,
                draftKey: newKey,
                createdAtTs: snap.createdAtTs,
                subject: snap.subject,
                body: snap.body,
                source: snap.source,
                label: snap.label,
                wordCount: snap.wordCount
            )
            if !target.contains(where: { $0.subject == rebound.subject && $0.body == rebound.body && $0.createdAtTs == rebound.createdAtTs }) {
                target.append(rebound)
            }
        }
        target.sort { $0.createdAtTs > $1.createdAtTs }
        if target.count > Self.maxSnapshotsPerDraft {
            target = Array(target.prefix(Self.maxSnapshotsPerDraft))
        }
        snapshotsByKey.removeValue(forKey: oldKey)
        snapshotsByKey[newKey] = target
        enforceDraftKeyCap()
        persistIfNeeded()
    }

    /// Seeds 3 realistic bilingual revisions in empty buckets for `--demo` showcase.
    public func seedDemoSnapshotsIfNeeded(
        draftKey: String,
        localeCode: String,
        nowTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        guard snapshots(for: draftKey).isEmpty else { return }
        let isZh = AppLanguage.from(code: localeCode) == .zhHans

        if isZh {
            saveSnapshot(
                draftKey: draftKey,
                subject: "关于下周产品发布会议的时间确认",
                body: """
                Alex 你好，

                下周我们将启动 Q4 新版本发布评审，想先和你同步初步的时间安排。
                附件稍后补充测试清单，方便的话请先看下周二上午是否合适。

                祝好，
                Jiabin
                """,
                source: .auto,
                label: nil,
                nowTs: nowTs - 1800
            )
            saveSnapshot(
                draftKey: draftKey,
                subject: "关于下周产品发布会议的时间确认（含议程）",
                body: """
                Alex 你好，

                下周二上午 10:00 我们将启动 Q4 发布评审会议，重点核对以下两项：
                1. 完成客户端全链路冒烟验证；
                2. 确认灰度发布节奏与回滚窗口。

                请确认该时段是否方便，谢谢！

                祝好，
                Jiabin
                """,
                source: .manual,
                label: "补充议程要点",
                nowTs: nowTs - 720
            )
            saveSnapshot(
                draftKey: draftKey,
                subject: "Q4 产品发布评审会议确认 — 周二 10:00",
                body: """
                Alex 你好，

                已锁定下周二上午 10:00 进行 Q4 发布评审（已预留 45 分钟），核心议程如下：
                1. 客户端与后台全链路验收结论；
                2. 灰度发布时间表、监控阈值与回滚方案；
                3. 对外 Release Notes 最终定稿。

                如周二前有需要补充的测试数据，欢迎随时回复同步！

                祝好，
                Jiabin
                """,
                source: .auto,
                label: nil,
                nowTs: nowTs - 180
            )
        } else {
            saveSnapshot(
                draftKey: draftKey,
                subject: "Quick check-in on next week's product launch review",
                body: """
                Hi Alex,

                We are kicking off the Q4 release review next week and wanted to confirm a quick slot with you.
                Let me know if Tuesday morning works on your end.

                Best,
                Jiabin
                """,
                source: .auto,
                label: nil,
                nowTs: nowTs - 1800
            )
            saveSnapshot(
                draftKey: draftKey,
                subject: "Q4 Launch Review — Agenda & Tuesday Morning Slot",
                body: """
                Hi Alex,

                Let's meet Tuesday at 10:00 AM for our Q4 launch review. Main topics:
                1. Final client smoke-test sign-off;
                2. Staged rollout schedule and rollback guardrails.

                Please let me know if that time still works for you!

                Best,
                Jiabin
                """,
                source: .manual,
                label: "Added agenda",
                nowTs: nowTs - 720
            )
            saveSnapshot(
                draftKey: draftKey,
                subject: "Confirmed: Q4 Launch Review — Tuesday 10:00 AM",
                body: """
                Hi Alex,

                Looking forward to our 45-minute Q4 launch review on Tuesday at 10:00 AM. Final agenda:
                1. End-to-end client and daemon sign-off metrics;
                2. Staged rollout timeline, alert thresholds, and rollback plan;
                3. Final polish on external Release Notes.

                Send over any extra QA notes ahead of Tuesday if needed!

                Best,
                Jiabin
                """,
                source: .auto,
                label: nil,
                nowTs: nowTs - 180
            )
        }
    }

    // MARK: - Private Helpers

    private func enforceDraftKeyCap() {
        guard snapshotsByKey.count > Self.maxDraftKeys else { return }
        let sortedKeys = snapshotsByKey.keys.sorted { lhs, rhs in
            let lTs = snapshotsByKey[lhs]?.first?.createdAtTs ?? 0
            let rTs = snapshotsByKey[rhs]?.first?.createdAtTs ?? 0
            if lTs != rTs {
                return lTs > rTs
            }
            return lhs < rhs
        }
        for staleKey in sortedKeys.dropFirst(Self.maxDraftKeys) {
            snapshotsByKey.removeValue(forKey: staleKey)
        }
    }

    private func loadFromDefaults() {
        guard let data = userDefaults.data(forKey: storageKey),
              let payload = try? JSONDecoder().decode(PersistedPayload.self, from: data) else {
            return
        }
        var restored: [String: [DraftSnapshot]] = [:]
        for (key, list) in payload.buckets where !list.isEmpty {
            let ordered = list.sorted { $0.createdAtTs > $1.createdAtTs }
            restored[key] = Array(ordered.prefix(Self.maxSnapshotsPerDraft))
        }
        snapshotsByKey = restored
        enforceDraftKeyCap()
    }

    private func persistIfNeeded() {
        guard !isDemoMode else { return }
        let payload = PersistedPayload(buckets: snapshotsByKey)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(payload) else { return }
        userDefaults.set(data, forKey: storageKey)
    }
}
