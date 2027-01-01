import Darwin
import Foundation
import Testing
@testable import PlumeClient
@testable import PlumeModels
@testable import PlumeProductivityKit

@Suite("Ask My Inbox 2.0 Scoped RAG Filters & History")
struct AskInboxScopeTests {
    @Test("AskInboxTimeWindow maps cleanly to daemon window_hours and bilingual labels")
    func timeWindowMappingsAndLabels() {
        #expect(AskInboxTimeWindow.all.windowHours == nil)
        #expect(AskInboxTimeWindow.last24h.windowHours == 24)
        #expect(AskInboxTimeWindow.last7d.windowHours == 168)
        #expect(AskInboxTimeWindow.last30d.windowHours == 720)

        #expect(AskInboxTimeWindow.all.summaryTitle(localeCode: "en") == nil)
        #expect(AskInboxTimeWindow.all.summaryTitle(localeCode: "zh-Hans") == nil)
        #expect(AskInboxTimeWindow.last7d.chipTitle(localeCode: "en") == "7d")
        #expect(AskInboxTimeWindow.last7d.chipTitle(localeCode: "zh-Hans") == "7 天")
        #expect(AskInboxTimeWindow.last7d.summaryTitle(localeCode: "en") == "Last 7d")
        #expect(AskInboxTimeWindow.last7d.summaryTitle(localeCode: "zh-Hans") == "近 7 天")
    }

    @Test("AskInboxScopeFilter normalizes sender, counts active filters, and builds bilingual provenance badges")
    func scopeFilterNormalizationAndSummaries() {
        let defaultFilter = AskInboxScopeFilter(sender: "  \n\t ")
        #expect(defaultFilter.normalizedSender == nil)
        #expect(defaultFilter.isDefault)
        #expect(defaultFilter.activeFilterCount == 0)
        #expect(defaultFilter.rpcWindowHours == nil)
        #expect(defaultFilter.rpcVipOnly == nil)
        #expect(defaultFilter.rpcHasAttachment == nil)
        #expect(defaultFilter.rpcSender == nil)
        #expect(defaultFilter.summaryTokens(localeCode: "en").isEmpty)
        #expect(defaultFilter.provenanceBadgeText(localeCode: "en") == nil)

        let scoped = AskInboxScopeFilter(
            timeWindow: .last7d,
            vipOnly: true,
            hasAttachment: true,
            sender: "  林知遥  "
        )
        #expect(!scoped.isDefault)
        #expect(scoped.activeFilterCount == 4)
        #expect(scoped.normalizedSender == "林知遥")
        #expect(scoped.canonicalized.sender == "林知遥")
        #expect(scoped.rpcWindowHours == 168)
        #expect(scoped.rpcVipOnly == true)
        #expect(scoped.rpcHasAttachment == true)
        #expect(scoped.rpcSender == "林知遥")

        #expect(
            scoped.summaryTokens(localeCode: "en")
                == ["Last 7d", "VIP", "Attachments", "From: 林知遥"]
        )
        #expect(
            scoped.provenanceBadgeText(localeCode: "en")
                == "Scope: Last 7d · VIP · Attachments · From: 林知遥"
        )
        #expect(
            scoped.summaryTokens(localeCode: "zh-Hans")
                == ["近 7 天", "VIP", "有附件", "发件人：林知遥"]
        )
        #expect(
            scoped.provenanceBadgeText(localeCode: "zh-Hans")
                == "检索范围：近 7 天 · VIP · 有附件 · 发件人：林知遥"
        )
    }

    @Test("AskInboxHistoryStore deduplicates case-insensitively on (question, scope), orders newest-first, and caps at 8")
    func historyStoreDedupOrderingAndCap() {
        var entries: [AskInboxHistoryEntry] = []

        // Blank questions are ignored
        entries = AskInboxHistoryStore.record(
            question: "   \n ",
            scope: AskInboxScopeFilter(vipOnly: true),
            into: entries,
            now: Date(timeIntervalSince1970: 100)
        )
        #expect(entries.isEmpty)

        // Fill 10 distinct entries -> capped at 8, newest first
        for i in 1...10 {
            entries = AskInboxHistoryStore.record(
                question: "Question \(i)",
                scope: AskInboxScopeFilter(timeWindow: i % 2 == 0 ? .last7d : .all),
                into: entries,
                now: Date(timeIntervalSince1970: TimeInterval(100 + i))
            )
        }
        #expect(entries.count == 8)
        #expect(entries.first?.question == "Question 10")
        #expect(entries.last?.question == "Question 3")

        // Same question with DIFFERENT scope stays distinct
        let differentScope = AskInboxScopeFilter(timeWindow: .last30d, vipOnly: true, sender: "Alice")
        entries = AskInboxHistoryStore.record(
            question: "Question 5",
            scope: differentScope,
            into: entries,
            now: Date(timeIntervalSince1970: 500)
        )
        #expect(entries.count == 8)
        #expect(entries.first?.question == "Question 5")
        #expect(entries.first?.scope == differentScope)

        // Same question + scope with different casing/whitespace promotes to top without duplicating
        let sameScopeWhitespace = AskInboxScopeFilter(timeWindow: .last30d, vipOnly: true, sender: "  alice ")
        entries = AskInboxHistoryStore.record(
            question: "  question 5  ",
            scope: sameScopeWhitespace,
            into: entries,
            now: Date(timeIntervalSince1970: 900)
        )
        #expect(entries.count == 8)
        #expect(entries.first?.question == "question 5")
        #expect(entries.first?.askedAt == Date(timeIntervalSince1970: 900))
        #expect(
            entries.filter {
                $0.question.lowercased() == "question 5" && $0.scope.vipOnly
            }.count == 1
        )

        // Removal by ID
        let targetId = try! #require(entries.first?.id)
        let afterRemove = AskInboxHistoryStore.remove(id: targetId, from: entries)
        #expect(afterRemove.count == 7)
        #expect(!afterRemove.contains(where: { $0.id == targetId }))
    }

    @Test("AskInboxHistoryStore isolates --demo mode from UserDefaults and provides bilingual demo seeds")
    func historyStoreDemoIsolationAndPersistence() throws {
        let suiteName = "com.plumemail.tests.askInboxScope.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let prodScope = AskInboxScopeFilter(timeWindow: .last24h, hasAttachment: true)
        let prodEntries = AskInboxHistoryStore.record(
            question: "Any invoices today?",
            scope: prodScope,
            into: [],
            now: Date(timeIntervalSince1970: 1_000)
        )
        AskInboxHistoryStore.savePersisted(prodEntries, userDefaults: defaults, isDemoMode: false)
        #expect(AskInboxHistoryStore.loadPersisted(userDefaults: defaults, isDemoMode: false) == prodEntries)

        // In --demo mode, loadPersisted returns empty without reading prod UserDefaults,
        // and savePersisted never overwrites or pollutes prod UserDefaults.
        #expect(AskInboxHistoryStore.loadPersisted(userDefaults: defaults, isDemoMode: true).isEmpty)

        let demoOnly = AskInboxHistoryStore.record(
            question: "Demo secret question",
            scope: AskInboxScopeFilter(vipOnly: true),
            into: [],
            now: Date(timeIntervalSince1970: 2_000)
        )
        AskInboxHistoryStore.savePersisted(demoOnly, userDefaults: defaults, isDemoMode: true)
        #expect(AskInboxHistoryStore.loadPersisted(userDefaults: defaults, isDemoMode: false) == prodEntries)

        // Demo seeds exist in both EN and ZH-Hans
        let enSeeds = AskInboxHistoryStore.demoSeedEntries(localeCode: "en", now: Date(timeIntervalSince1970: 10_000))
        let zhSeeds = AskInboxHistoryStore.demoSeedEntries(localeCode: "zh-Hans", now: Date(timeIntervalSince1970: 10_000))
        #expect(enSeeds.count == 3)
        #expect(zhSeeds.count == 3)
        #expect(enSeeds.allSatisfy { !$0.question.isEmpty && !$0.scope.isDefault })
        #expect(zhSeeds.allSatisfy { !$0.question.isEmpty && !$0.scope.isDefault })
        #expect(enSeeds != zhSeeds)
    }

    @Test("AskInboxScopeL10n has 100% EN and ZH-Hans key parity and matching format placeholders")
    func localizationKeyAndPlaceholderParity() {
        let enKeys = Set(AskInboxScopeL10n.enTable.keys)
        let zhKeys = Set(AskInboxScopeL10n.zhHansTable.keys)
        let declaredKeys = Set(AskInboxScopeL10n.allKeys)

        #expect(!enKeys.isEmpty)
        #expect(enKeys == zhKeys)
        #expect(enKeys == declaredKeys)

        for key in declaredKeys {
            let enVal = AskInboxScopeL10n.enTable[key] ?? ""
            let zhVal = AskInboxScopeL10n.zhHansTable[key] ?? ""
            #expect(!enVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            #expect(!zhVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            #expect(extractPlaceholders(enVal) == extractPlaceholders(zhVal))
        }
    }

    @Test("PlumeAPIClient.aiAskInbox encodes scoped RAG filter fields over Unix socket RPC")
    func clientRpcSerializesScopedRagFilters() async throws {
        let sockPath = "/tmp/plume-ask-scope-\(UUID().uuidString.prefix(8)).sock"
        defer { unlink(sockPath) }

        let listenFd = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
        #expect(listenFd >= 0)
        defer { Darwin.close(listenFd) }

        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        let pathBytes = Array(sockPath.utf8)
        withUnsafeMutableBytes(of: &addr.sun_path) { buf in
            for (i, b) in pathBytes.enumerated() { buf[i] = b }
            buf[pathBytes.count] = 0
        }
        let bindRes = withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
                Darwin.bind(listenFd, sa, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        #expect(bindRes == 0)
        #expect(Darwin.listen(listenFd, 4) == 0)

        final class CaptureBox: @unchecked Sendable {
            private let lock = NSLock()
            private var capturedParams: [String: Any]?
            private var capturedMethod: String?
            private var done = false
            private var continuation: (() -> Void)?

            func store(method: String, params: [String: Any]) {
                lock.lock()
                capturedMethod = method
                capturedParams = params
                done = true
                let cb = continuation
                continuation = nil
                lock.unlock()
                cb?()
            }

            func wait() async -> (method: String?, params: [String: Any]) {
                await withCheckedContinuation { (cont: CheckedContinuation<(String?, [String: Any]), Never>) in
                    lock.lock()
                    if done {
                        let res = (capturedMethod, capturedParams ?? [:])
                        lock.unlock()
                        cont.resume(returning: res)
                        return
                    }
                    continuation = { [weak self] in
                        guard let self else {
                            cont.resume(returning: (nil, [:]))
                            return
                        }
                        self.lock.lock()
                        let res = (self.capturedMethod, self.capturedParams ?? [:])
                        self.lock.unlock()
                        cont.resume(returning: res)
                    }
                    lock.unlock()
                }
            }
        }

        let box = CaptureBox()
        DispatchQueue.global(qos: .userInitiated).async {
            var pfd = pollfd(fd: listenFd, events: Int16(POLLIN), revents: 0)
            guard Darwin.poll(&pfd, 1, 15_000) > 0 else { return }
            let conn = Darwin.accept(listenFd, nil, nil)
            guard conn >= 0 else { return }
            defer { Darwin.close(conn) }

            var raw = Data()
            var chunk = [UInt8](repeating: 0, count: 4096)
            while true {
                var rpfd = pollfd(fd: conn, events: Int16(POLLIN), revents: 0)
                guard Darwin.poll(&rpfd, 1, 10_000) > 0 else { break }
                let n = Darwin.read(conn, &chunk, chunk.count)
                if n <= 0 { break }
                raw.append(contentsOf: chunk[0..<n])
                if raw.contains(0x0A) { break }
            }
            guard let lineData = (raw.split(separator: 0x0A) as [Data]).first.map(Data.init),
                  let reqObj = try? JSONSerialization.jsonObject(with: lineData) as? [String: Any],
                  let id = reqObj["id"] as? String,
                  let method = reqObj["method"] as? String else {
                return
            }
            let params = reqObj["params"] as? [String: Any] ?? [:]
            box.store(method: method, params: params)

            let respObj: [String: Any] = [
                "id": id,
                "result": [
                    "answer": "Filtered result",
                    "citations": [],
                    "retrieved_count": 1,
                ],
            ]
            if let respData = try? JSONSerialization.data(withJSONObject: respObj) {
                var line = respData
                line.append(0x0A)
                line.withUnsafeBytes { buf in
                    if let base = buf.baseAddress {
                        _ = Darwin.write(conn, base, buf.count)
                    }
                }
            }
        }

        let client = PlumeAPIClient(config: .localSocket(path: sockPath))
        let result = try await client.aiAskInbox(
            question: "Any PDFs?",
            accountId: "work",
            locale: "en",
            windowHours: 168,
            sender: "  Alice  ",
            vipOnly: true,
            hasAttachment: true
        )
        let captured = await box.wait()

        #expect(result.answer == "Filtered result")
        #expect(result.retrievedCount == 1)
        #expect(captured.method == "ai.ask_inbox")
        #expect(captured.params["question"] as? String == "Any PDFs?")
        #expect(captured.params["account_id"] as? String == "work")
        #expect(captured.params["locale"] as? String == "en")
        #expect(captured.params["window_hours"] as? Int == 168)
        #expect(captured.params["sender"] as? String == "Alice")
        #expect(captured.params["vip_only"] as? Bool == true)
        #expect(captured.params["has_attachment"] as? Bool == true)
    }

    private func extractPlaceholders(_ text: String) -> [String] {
        let pattern = #"%[@dDuUxXoOfeEgGcCsSpaA]|%ll[du]"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let nsRange = NSRange(text.startIndex..<text.endIndex, in: text)
        return regex.matches(in: text, range: nsRange).compactMap { match in
            Range(match.range, in: text).map { String(text[$0]) }
        }
    }
}
