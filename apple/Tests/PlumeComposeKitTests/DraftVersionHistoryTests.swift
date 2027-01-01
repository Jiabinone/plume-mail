import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeComposeKit

@Test("Mixed English and CJK tokenization preserves exact text and splits CJK by character")
func mixedTokenizationPreservesOriginalText() {
    let sample = "Hi Alex, 请确认 Q4 发布计划! Thanks."
    let tokens = DraftDiffEngine.tokenize(sample)
    #expect(tokens.joined() == sample)
    #expect(tokens.contains("Hi"))
    #expect(tokens.contains("Alex"))
    #expect(tokens.contains("请"))
    #expect(tokens.contains("确"))
    #expect(tokens.contains("认"))
    #expect(tokens.contains("Q4"))
    #expect(tokens.contains("发"))
    #expect(tokens.contains("布"))
}

@Test("Word count handles English, Chinese, and mixed bilingual drafts")
func wordCountSupportsMixedBilingualText() {
    #expect(DraftVersionHistoryHelpers.wordCount(for: "") == 0)
    #expect(DraftVersionHistoryHelpers.wordCount(for: "   \n\t  ") == 0)
    #expect(DraftVersionHistoryHelpers.wordCount(for: "Hello world, 2026!") == 3)
    #expect(DraftVersionHistoryHelpers.wordCount(for: "你好，世界！") == 4)
    #expect(DraftVersionHistoryHelpers.wordCount(for: "Hi Alex，请确认 Q4 方案。") == 8)
}

@Test("LCS word-level diff detects English, Chinese, and mixed additions and removals accurately")
func lcsDiffDetectsMixedChanges() {
    let oldText = "Hi Alex, please review the draft proposal by Friday.\n请确认周五前发送。"
    let newText = "Hi Alex, please review the final proposal by Monday.\n请尽快确认周一下午发送。"

    let result = DraftDiffEngine.diff(old: oldText, new: newText)
    #expect(!result.usedFallback)
    #expect(result.stats.hasChanges)
    #expect(result.stats.removedWords > 0)
    #expect(result.stats.addedWords > 0)

    let reconstructedOld = result.segments.compactMap { segment -> String? in
        switch segment {
        case .unchanged(let text), .removed(let text): return text
        case .added: return nil
        }
    }.joined()
    let reconstructedNew = result.segments.compactMap { segment -> String? in
        switch segment {
        case .unchanged(let text), .added(let text): return text
        case .removed: return nil
        }
    }.joined()

    #expect(reconstructedOld == oldText)
    #expect(reconstructedNew == newText)

    let removedJoined = result.segments.compactMap {
        if case .removed(let text) = $0 { return text }
        return nil
    }.joined()
    let addedJoined = result.segments.compactMap {
        if case .added(let text) = $0 { return text }
        return nil
    }.joined()

    #expect(removedJoined.contains("draft"))
    #expect(removedJoined.contains("Friday"))
    #expect(addedJoined.contains("final"))
    #expect(addedJoined.contains("Monday"))
    #expect(addedJoined.contains("尽快"))
}

@Test("Identical inputs yield a single unchanged segment and zero diff stats")
func identicalInputsYieldNoChanges() {
    let text = "Hello 世界"
    let result = DraftDiffEngine.diff(old: text, new: text)
    #expect(result.segments == [.unchanged(text)])
    #expect(result.stats == DraftDiffStats(addedWords: 0, removedWords: 0, hasChanges: false))
    #expect(!result.usedFallback)
}

@Test("Long drafts exceeding maxTokens fall back safely to prefix/suffix diff")
func longDraftFallsBackToPrefixSuffixDiff() {
    let prefix = "Intro sentence stays unchanged. "
    let suffix = " Closing sentence stays unchanged."
    let oldMiddle = (0..<40).map { "oldword\($0)" }.joined(separator: " ")
    let newMiddle = (0..<40).map { "newword\($0)" }.joined(separator: " ")
    let oldText = prefix + oldMiddle + suffix
    let newText = prefix + newMiddle + suffix

    let result = DraftDiffEngine.diff(old: oldText, new: newText, maxTokens: 30)
    #expect(result.usedFallback)
    #expect(result.stats.hasChanges)
    #expect(result.stats.removedWords == 40)
    #expect(result.stats.addedWords == 40)

    let reconstructedOld = result.segments.compactMap { segment -> String? in
        switch segment {
        case .unchanged(let text), .removed(let text): return text
        case .added: return nil
        }
    }.joined()
    let reconstructedNew = result.segments.compactMap { segment -> String? in
        switch segment {
        case .unchanged(let text), .added(let text): return text
        case .removed: return nil
        }
    }.joined()
    #expect(reconstructedOld == oldText)
    #expect(reconstructedNew == newText)
    if case .unchanged(let firstText) = result.segments.first {
        #expect(firstText == prefix)
    } else {
        Issue.record("Expected common prefix to remain unchanged in fallback diff")
    }
    if case .unchanged(let lastText) = result.segments.last {
        #expect(lastText == suffix)
    } else {
        Issue.record("Expected common suffix to remain unchanged in fallback diff")
    }
}

@Test("Draft key derivation produces deterministic distinct keys across account, reply, and draftUid")
func draftKeyDerivationIsStableAndDistinct() {
    let k1 = DraftVersionHistoryHelpers.draftKey(accountId: "work", replyMessageId: "<msg-1@ex.com>", draftUid: nil)
    let k2 = DraftVersionHistoryHelpers.draftKey(accountId: "work", replyMessageId: "<msg-1@ex.com>", draftUid: 42)
    let k3 = DraftVersionHistoryHelpers.draftKey(accountId: "work", replyMessageId: nil, draftUid: 42)
    let k4 = DraftVersionHistoryHelpers.draftKey(accountId: "personal", replyMessageId: nil, draftUid: 42)
    let k5 = DraftVersionHistoryHelpers.draftKey(accountId: "work", replyMessageId: nil, draftUid: nil)

    // Reply key remains stable even after draftUid is assigned during autosave
    #expect(k1 == k2)
    #expect(k2 != k3)
    #expect(k3 != k4)
    #expect(k3 != k5)
    #expect(!k5.isEmpty)
}

@MainActor
@Test("Store enforces 25-snapshot cap, 40-draft-key cap, and skips consecutive duplicates")
func storeEnforcesCapsAndSkipsDuplicates() {
    let suiteName = "plume.tests.draftHistory.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suiteName)!
    defer { defaults.removePersistentDomain(forName: suiteName) }

    let store = DraftVersionHistoryStore(userDefaults: defaults, isDemoMode: false)
    let key = "work|reply|<msg-cap>"

    // Consecutive duplicate (subject, body) is skipped
    let first = store.saveSnapshot(draftKey: key, subject: "S1", body: "Hello v1", source: .manual, nowTs: 1000)
    let dup = store.saveSnapshot(draftKey: key, subject: "S1", body: "Hello v1", source: .auto, nowTs: 1010)
    #expect(first != nil)
    #expect(dup == nil)
    #expect(store.snapshots(for: key).count == 1)

    // Non-consecutive identical content IS recorded when intermediate revision changed it
    let second = store.saveSnapshot(draftKey: key, subject: "S1", body: "Hello v2", source: .auto, nowTs: 1020)
    let third = store.saveSnapshot(draftKey: key, subject: "S1", body: "Hello v1", source: .manual, nowTs: 1030)
    #expect(second != nil)
    #expect(third != nil)
    #expect(store.snapshots(for: key).count == 3)
    #expect(store.snapshots(for: key).first?.body == "Hello v1")

    // Ring buffer caps at 25 snapshots per key, preserving newest
    for idx in 4...30 {
        store.saveSnapshot(
            draftKey: key,
            subject: "S1",
            body: "Revision \(idx)",
            source: .auto,
            nowTs: Int64(1000 + idx * 10)
        )
    }
    let kept = store.snapshots(for: key)
    #expect(kept.count == DraftVersionHistoryStore.maxSnapshotsPerDraft)
    #expect(kept.first?.body == "Revision 30")
    #expect(kept.last?.body == "Revision 6")

    // Key eviction caps total distinct draft keys at 40, trimming oldest keys
    for k in 1...42 {
        store.saveSnapshot(
            draftKey: "other|uid|\(k)",
            subject: "Sub \(k)",
            body: "Body \(k)",
            source: .manual,
            nowTs: Int64(2000 + k)
        )
    }
    #expect(store.draftKeyCount == DraftVersionHistoryStore.maxDraftKeys)
    // Original key had older timestamp (1300) and oldest key 1/2 (2001, 2002) should be evicted
    #expect(store.snapshots(for: key).isEmpty)
    #expect(store.snapshots(for: "other|uid|1").isEmpty)
    #expect(store.snapshots(for: "other|uid|2").isEmpty)
    #expect(!store.snapshots(for: "other|uid|42").isEmpty)
}

@MainActor
@Test("Store persists across reloads, deletes/clears, and creates beforeRestore safety checkpoint")
func storePersistsDeletesAndCreatesBeforeRestoreCheckpoint() throws {
    let suiteName = "plume.tests.draftHistory.persist.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suiteName)!
    defer { defaults.removePersistentDomain(forName: suiteName) }

    let key = "work|uid|99"
    let store = DraftVersionHistoryStore(userDefaults: defaults, isDemoMode: false)
    let v1 = try #require(
        store.saveSnapshot(
            draftKey: key,
            subject: "Old Subject",
            body: "Initial paragraph.",
            source: .manual,
            label: "v1",
            nowTs: 500
        )
    )
    let v2 = try #require(
        store.saveSnapshot(
            draftKey: key,
            subject: "Mid Subject",
            body: "Middle paragraph.",
            source: .auto,
            nowTs: 600
        )
    )

    // Reload from same UserDefaults
    let reloaded = DraftVersionHistoryStore(userDefaults: defaults, isDemoMode: false)
    #expect(reloaded.snapshots(for: key).count == 2)
    #expect(reloaded.snapshots(for: key).last?.label == "v1")

    // Restore v1 while unsaved edits exist -> must record .beforeRestore checkpoint
    let restored = reloaded.restoreSnapshot(
        v1,
        currentSubject: "Unsaved Subject",
        currentBody: "Unsaved latest edits.",
        nowTs: 700
    )
    #expect(restored.subject == "Old Subject")
    #expect(restored.body == "Initial paragraph.")
    #expect(restored.preRestoreSnapshot?.source == .beforeRestore)
    #expect(restored.preRestoreSnapshot?.body == "Unsaved latest edits.")
    #expect(reloaded.snapshots(for: key).first?.source == .beforeRestore)

    // Delete single snapshot and clear remaining
    reloaded.deleteSnapshot(id: v2.id, draftKey: key)
    #expect(!reloaded.snapshots(for: key).contains(where: { $0.id == v2.id }))
    reloaded.clearSnapshots(for: key)
    #expect(reloaded.snapshots(for: key).isEmpty)
}

@MainActor
@Test("Demo mode isolates from UserDefaults and seeds bilingual demo revisions")
func demoModeIsolatesPersistenceAndSeedsRevisions() {
    let suiteName = "plume.tests.draftHistory.demo.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suiteName)!
    defer { defaults.removePersistentDomain(forName: suiteName) }

    let liveStore = DraftVersionHistoryStore(userDefaults: defaults, isDemoMode: false)
    liveStore.saveSnapshot(draftKey: "live|uid|1", subject: "Live", body: "Real data", source: .manual, nowTs: 100)

    let demoStore = DraftVersionHistoryStore(userDefaults: defaults, isDemoMode: true)
    #expect(demoStore.snapshots(for: "live|uid|1").isEmpty)

    demoStore.seedDemoSnapshotsIfNeeded(draftKey: "demo|1", localeCode: "zh-Hans", nowTs: 1000)
    let zhSnapshots = demoStore.snapshots(for: "demo|1")
    #expect(zhSnapshots.count == 3)
    #expect(zhSnapshots.contains(where: { $0.body.contains("发布") || $0.subject.contains("发布") }))

    demoStore.seedDemoSnapshotsIfNeeded(draftKey: "demo|en", localeCode: "en", nowTs: 1000)
    let enSnapshots = demoStore.snapshots(for: "demo|en")
    #expect(enSnapshots.count == 3)

    // Demo writes must never touch UserDefaults
    let reloadedLive = DraftVersionHistoryStore(userDefaults: defaults, isDemoMode: false)
    #expect(reloadedLive.snapshots(for: "demo|1").isEmpty)
    #expect(reloadedLive.snapshots(for: "live|uid|1").count == 1)
}

@Test("DraftVersionHistoryL10n has 100% EN and ZH-Hans key and specifier parity")
func draftVersionHistoryL10nParity() {
    let enKeys = Set(DraftVersionHistoryL10n.enTable.keys)
    let zhKeys = Set(DraftVersionHistoryL10n.zhHansTable.keys)
    #expect(enKeys == zhKeys)
    #expect(!enKeys.isEmpty)

    let specifierRegex = try! NSRegularExpression(pattern: "%(?:lld|d|@|f)")
    for key in enKeys.sorted() {
        let en = DraftVersionHistoryL10n.enTable[key]!
        let zh = DraftVersionHistoryL10n.zhHansTable[key]!
        #expect(!en.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        #expect(!zh.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

        let enSpecs = specifierRegex.matches(in: en, range: NSRange(en.startIndex..., in: en))
            .map { (en as NSString).substring(with: $0.range) }
        let zhSpecs = specifierRegex.matches(in: zh, range: NSRange(zh.startIndex..., in: zh))
            .map { (zh as NSString).substring(with: $0.range) }
        #expect(enSpecs == zhSpecs)
    }

    #expect(DraftVersionHistoryL10n.string("history.popover.title", localeCode: "en") != "history.popover.title")
    #expect(DraftVersionHistoryL10n.string("history.popover.title", localeCode: "zh-Hans") != "history.popover.title")
    #expect(DraftVersionHistoryL10n.format("history.stats.added_fmt", localeCode: "en", Int64(4)).contains("4"))
}
