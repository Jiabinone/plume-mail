import Darwin
import Foundation
import Testing
import PlumeModels
import PlumeAppCore
import PlumeClient

@Test func briefingModelsDecodeWithOptionalDefaultsAndNotConfiguredDetection() throws {
    let briefingJson = """
    {
      "headline": "今日收件箱简报：1 封需优先回复，1 封账单通知。",
      "generated_at_ts": 1798560000,
      "window_hours": 48,
      "analyzed_count": 12,
      "sections": [
        {
          "kind": "urgent_replies",
          "title": "优先回复",
          "items": [
            {
              "message_id": "work:INBOX:201",
              "sender_name": "林知遥",
              "subject": "Re: Plume macOS 原生客户端视觉与交互定稿评审",
              "summary": "需要今天下午 4 点前确认撤销发送窗口与信任发件人按钮方案。",
              "urgency": "high",
              "date_ts": 1798559100
            },
            {
              "message_id": "work:INBOX:202",
              "sender_name": "Alex Chen",
              "subject": "Release checklist",
              "summary": "Please review before Friday.",
              "date_ts": 1798558000
            }
          ]
        },
        {
          "kind": "bills_and_deliveries",
          "title": "账单与物流",
          "items": []
        },
        {
          "kind": "follow_ups",
          "title": "跟进与提醒",
          "items": []
        },
        {
          "kind": "highlights",
          "title": "其他要点",
          "items": []
        }
      ]
    }
    """

    let briefing = try JSONDecoder().decode(AiDailyBriefingResult.self, from: Data(briefingJson.utf8))
    #expect(briefing.headline == "今日收件箱简报：1 封需优先回复，1 封账单通知。")
    #expect(briefing.generatedAtTs == 1_798_560_000)
    #expect(briefing.windowHours == 48)
    #expect(briefing.analyzedCount == 12)
    #expect(briefing.sections.count == 4)
    #expect(briefing.sections[0].kind == .urgentReplies)
    #expect(briefing.sections[0].items.count == 2)
    #expect(briefing.sections[0].items[0].messageId == "work:INBOX:201")
    #expect(briefing.sections[0].items[0].urgency == .high)
    #expect(briefing.sections[0].items[1].urgency == .normal)
    #expect(briefing.sections[1].kind == .billsAndDeliveries)
    #expect(briefing.sections[2].kind == .followUps)
    #expect(briefing.sections[3].kind == .highlights)

    let askJson = """
    {
      "answer": "林知遥在评审邮件中附带了视觉定稿 PDF。",
      "citations": [
        {
          "message_id": "work:INBOX:201",
          "sender_name": "林知遥",
          "subject": "Re: Plume macOS 原生客户端视觉与交互定稿评审",
          "snippet": "附件包含最新视觉定稿 PDF 与交互说明。",
          "date_ts": 1798559100
        }
      ],
      "retrieved_count": 3
    }
    """
    let askResult = try JSONDecoder().decode(AiAskInboxResult.self, from: Data(askJson.utf8))
    #expect(askResult.answer.contains("视觉定稿 PDF"))
    #expect(askResult.retrievedCount == 3)
    #expect(askResult.citations.count == 1)
    #expect(askResult.citations[0].messageId == "work:INBOX:201")
    #expect(askResult.citations[0].senderName == "林知遥")

    #expect(BriefingDrawerMode.briefing.rawValue == "briefing")
    #expect(BriefingDrawerMode.ask.rawValue == "ask")

    #expect(AiBriefingHelper.isNotConfiguredError("AI_NOT_CONFIGURED: please configure AI provider"))
    #expect(AiBriefingHelper.isNotConfiguredError("Please configure an AI provider in Settings -> AI"))
    #expect(AiBriefingHelper.isNotConfiguredError("Settings → AI is required"))
    #expect(!AiBriefingHelper.isNotConfiguredError("Connection timed out"))

    // Retry fallback resolution (Non-Blocker 2)
    #expect(
        AiBriefingHelper.resolveAskQuestion(
            explicit: "  Explicit query  ",
            currentInput: "Current",
            lastQuestion: "Last"
        ) == "Explicit query"
    )
    #expect(
        AiBriefingHelper.resolveAskQuestion(
            explicit: nil,
            currentInput: "  Current query ",
            lastQuestion: "Last"
        ) == "Current query"
    )
    #expect(
        AiBriefingHelper.resolveAskQuestion(
            explicit: nil,
            currentInput: "   ",
            lastQuestion: "  Retry last question  "
        ) == "Retry last question"
    )
    #expect(
        AiBriefingHelper.resolveAskQuestion(
            explicit: "  ",
            currentInput: "",
            lastQuestion: "Retry after blank explicit"
        ) == "Retry after blank explicit"
    )
    #expect(
        AiBriefingHelper.resolveAskQuestion(
            explicit: nil,
            currentInput: "  ",
            lastQuestion: "\n"
        ) == nil
    )
}

@Test func launchOptionsParseBriefingFlagsAndEnvironment() {
    let cli = PlumeLaunchOptions.parse(
        arguments: [
            "PlumeApp",
            "--demo",
            "--open-briefing",
            "--briefing-tab", "ask",
            "--demo-ask", "林知遥发了什么附件？",
        ],
        environment: [:]
    )
    #expect(cli.openBriefing == true)
    #expect(cli.briefingTab == "ask")
    #expect(cli.demoAskQuestion == "林知遥发了什么附件？")

    let env = PlumeLaunchOptions.parse(
        arguments: ["PlumeApp"],
        environment: [
            "PLUME_OPEN_BRIEFING": "1",
            "PLUME_BRIEFING_TAB": "BRIEFING",
            "PLUME_DEMO_ASK": "Which bills arrived recently?",
        ]
    )
    #expect(env.openBriefing == true)
    #expect(env.briefingTab == "briefing")
    #expect(env.demoAskQuestion == "Which bills arrived recently?")

    let invalidTab = PlumeLaunchOptions.parse(
        arguments: ["PlumeApp", "--briefing-tab", "unknown"],
        environment: [:]
    )
    #expect(invalidTab.openBriefing == false)
    #expect(invalidTab.briefingTab == nil)
    #expect(invalidTab.demoAskQuestion == nil)
}

@Test func plumeApiClientUnixSocketRoundTripsDailyBriefingAndAskInboxContract() async throws {
    let sockPath = "/tmp/plume-briefing-\(UUID().uuidString.prefix(8)).sock"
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
    #expect(Darwin.listen(listenFd, 8) == 0)

    final class CaptureBox: @unchecked Sendable {
        private let lock = NSLock()
        private var requests: [(method: String, params: [String: Any])] = []
        private var finished = false
        private var completion: (() -> Void)?

        func record(method: String, params: [String: Any]) {
            lock.lock()
            requests.append((method: method, params: params))
            lock.unlock()
        }

        func snapshotRequests() -> [(method: String, params: [String: Any])] {
            lock.lock()
            defer { lock.unlock() }
            return requests
        }

        func markFinished() {
            lock.lock()
            finished = true
            let cb = completion
            completion = nil
            lock.unlock()
            cb?()
        }

        func waitFinished() async {
            await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
                lock.lock()
                if finished {
                    lock.unlock()
                    cont.resume()
                    return
                }
                completion = { cont.resume() }
                lock.unlock()
            }
        }
    }
    let box = CaptureBox()

    DispatchQueue.global(qos: .userInitiated).async {
        defer { box.markFinished() }
        for _ in 0..<2 {
            var pfd = pollfd(fd: listenFd, events: Int16(POLLIN), revents: 0)
            guard Darwin.poll(&pfd, 1, 30_000) > 0 else { return }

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
            box.record(method: method, params: params)

            let resultObj: [String: Any]
            switch method {
            case "ai.daily_briefing":
                resultObj = [
                    "headline": "今日收件箱简报：1 封待回复。",
                    "generated_at_ts": 1_798_560_000,
                    "window_hours": params["window_hours"] as? Int ?? 48,
                    "analyzed_count": 12,
                    "sections": [
                        [
                            "kind": "urgent_replies",
                            "title": "优先回复",
                            "items": [
                                [
                                    "message_id": "work:INBOX:201",
                                    "sender_name": "林知遥",
                                    "subject": "Re: Plume macOS 原生客户端视觉与交互定稿评审",
                                    "summary": "需要今天下午 4 点前确认方案。",
                                    "urgency": "high",
                                    "date_ts": 1_798_559_100,
                                ]
                            ],
                        ]
                    ],
                ]
            case "ai.ask_inbox":
                resultObj = [
                    "answer": "林知遥发来了视觉定稿 PDF。",
                    "citations": [
                        [
                            "message_id": "work:INBOX:201",
                            "sender_name": "林知遥",
                            "subject": "Re: Plume macOS 原生客户端视觉与交互定稿评审",
                            "snippet": "附件包含最新视觉定稿 PDF。",
                            "date_ts": 1_798_559_100,
                        ]
                    ],
                    "retrieved_count": 3,
                ]
            default:
                resultObj = [:]
            }

            let respObj: [String: Any] = ["id": id, "result": resultObj]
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
    }

    let client = PlumeAPIClient(config: .localSocket(path: sockPath))
    let briefing = try await client.aiDailyBriefing(locale: "zh-Hans", windowHours: 72, forceRefresh: true)
    let answer = try await client.aiAskInbox(question: "林知遥发了什么附件？", accountId: "work", locale: "zh-Hans")
    await box.waitFinished()

    #expect(briefing.headline == "今日收件箱简报：1 封待回复。")
    #expect(briefing.windowHours == 72)
    #expect(briefing.analyzedCount == 12)
    #expect(briefing.sections.count == 1)
    #expect(briefing.sections[0].items[0].messageId == "work:INBOX:201")

    #expect(answer.answer == "林知遥发来了视觉定稿 PDF。")
    #expect(answer.retrievedCount == 3)
    #expect(answer.citations.count == 1)
    #expect(answer.citations[0].messageId == "work:INBOX:201")

    let reqs = box.snapshotRequests()
    #expect(reqs.count == 2)
    #expect(reqs[0].method == "ai.daily_briefing")
    #expect(reqs[0].params["locale"] as? String == "zh-Hans")
    #expect(reqs[0].params["window_hours"] as? Int == 72)
    #expect(reqs[0].params["force_refresh"] as? Bool == true)

    #expect(reqs[1].method == "ai.ask_inbox")
    #expect(reqs[1].params["question"] as? String == "林知遥发了什么附件？")
    #expect(reqs[1].params["account_id"] as? String == "work")
    #expect(reqs[1].params["locale"] as? String == "zh-Hans")
}
