import Darwin
import Foundation
import Testing
import PlumeModels
import PlumeAppCore
import PlumeClient

@Test func translationHelpersWorkCleanly() {
    let plainParagraphs = EmailTranslationHelper.extractParagraphs(
        textBody: "First paragraph.\r\n\r\nSecond paragraph.\n\nThird line."
    )
    #expect(plainParagraphs == ["First paragraph.", "Second paragraph.", "Third line."])

    let htmlParagraphs = EmailTranslationHelper.extractParagraphs(
        textBody: "",
        fallbackHTML: "<style>.x{}</style><p>Hello &amp; welcome</p><p>Second &lt;block&gt;</p>"
    )
    #expect(htmlParagraphs == ["Hello & welcome", "Second <block>"])

    #expect(EmailTranslationHelper.smartTargetLanguage(for: "Please verify your device sign in attempt.", preferredDefault: .en) == .zhHans)
    #expect(EmailTranslationHelper.smartTargetLanguage(for: "您好，请确认今天下午四点的评审会议时间。", preferredDefault: .zhHans) == .en)

    let pairedExact = EmailTranslationHelper.pairParagraphs(
        originals: ["Hello", "Goodbye"],
        translatedBody: "你好\n\n再见"
    )
    #expect(pairedExact.count == 2)
    #expect(pairedExact[0].original == "Hello" && pairedExact[0].translated == "你好")
    #expect(pairedExact[1].original == "Goodbye" && pairedExact[1].translated == "再见")

    let pairedCollapsed = EmailTranslationHelper.pairParagraphs(
        originals: ["Line one", "Line two"],
        translatedBody: "第一行和第二行"
    )
    #expect(pairedCollapsed.count == 1)
    #expect(pairedCollapsed[0].original.contains("Line one") && pairedCollapsed[0].original.contains("Line two"))
    #expect(pairedCollapsed[0].translated == "第一行和第二行")
}

@Test func htmlLayoutPreservingTranslationWorksCleanly() {
    let sampleHtml = """
    <style>div > p { color: #24292f; }</style>
    <!--[if mso]><table><tr><td>MSO Fallback</td></tr></table><![endif]-->
    <div class="card">
      <h2>Deploy Website to GitHub Pages: Some jobs were not successful</h2>
      <a class="btn" style="background:#2da44e;color:#fff" href="https://github.com/org/repo/actions/runs/1?email_source=notifications&amp;email_token=ABC">View workflow run</a>
      <table>
        <thead><tr><th>Status</th><th>Job</th></tr></thead>
        <tbody>
          <tr>
            <td><strong>Deploy Website / build</strong><br>Succeeded in 14 seconds</td>
            <td>1</td>
          </tr>
        </tbody>
      </table>
      <p>Release <code>v0.1.16</code> commit e8d9c87 at https://github.com/org/repo/actions/runs/1</p>
      <p>Click <a href="https://github.com/settings/notifications">here</a> to manage notifications.</p>
      <p>GitHub, Inc.</p>
    </div>
    """

    let prepared = EmailHtmlTranslator.prepare(html: sampleHtml)
    #expect(prepared.hasTranslatableContent)

    // Non-translatable items must NOT appear in uniqueTexts
    #expect(!prepared.uniqueTexts.contains(where: { $0.contains("div > p") }))
    #expect(!prepared.uniqueTexts.contains(where: { $0.contains("MSO Fallback") }))
    #expect(!prepared.uniqueTexts.contains("v0.1.16"))
    #expect(!prepared.uniqueTexts.contains("e8d9c87"))
    #expect(!prepared.uniqueTexts.contains("1"))
    #expect(!prepared.uniqueTexts.contains(where: { $0.contains("email_source=notifications") }))
    #expect(!prepared.uniqueTexts.contains(where: { $0.hasPrefix("https://") }))

    // Translatable texts must be extracted
    #expect(prepared.uniqueTexts.contains("View workflow run"))
    #expect(prepared.uniqueTexts.contains("Status"))
    #expect(prepared.uniqueTexts.contains("Succeeded in 14 seconds"))

    var translations: [Int: String] = [:]
    for (idx, text) in prepared.uniqueTexts.enumerated() {
        switch text {
        case "Deploy Website to GitHub Pages: Some jobs were not successful":
            translations[idx] = "将网站部署到 GitHub Pages：部分作业 <未成功> & 需检查"
        case "View workflow run":
            translations[idx] = "查看工作流运行"
        case "Status":
            translations[idx] = "状态"
        case "Job":
            translations[idx] = "作业"
        case "Deploy Website / build":
            translations[idx] = "部署网站 / 构建"
        case "Succeeded in 14 seconds":
            translations[idx] = "14 秒内成功"
        case "Click":
            translations[idx] = "点击"
        case "here":
            translations[idx] = "这里"
        case "to manage notifications.":
            translations[idx] = "以管理通知。"
        case "GitHub, Inc.":
            translations[idx] = "GitHub, Inc."
        default:
            translations[idx] = text
        }
    }

    let translated = prepared.renderTranslatedHtml(translations: translations)
    // Preserves style, MSO comment, button href/style, code, numeric cell
    #expect(translated.contains("<style>div > p { color: #24292f; }</style>"))
    #expect(translated.contains("<!--[if mso]><table><tr><td>MSO Fallback</td></tr></table><![endif]-->"))
    #expect(translated.contains("href=\"https://github.com/org/repo/actions/runs/1?email_source=notifications&amp;email_token=ABC\""))
    #expect(translated.contains(">查看工作流运行</a>"))
    #expect(translated.contains("<code>v0.1.16</code>"))
    #expect(translated.contains("<td>1</td>"))
    // Escapes < and & in translated text safely
    #expect(translated.contains("部分作业 &lt;未成功&gt; &amp; 需检查"))

    let bilingual = prepared.renderBilingualHtml(translations: translations)
    // Compact inline inside button <a> and table header <th>
    #expect(bilingual.contains("View workflow run<span class=\"plume-bi-tr-inline\"> · 查看工作流运行</span>"))
    #expect(bilingual.contains("Status<span class=\"plume-bi-tr-inline\"> · 状态</span>"))
    // Block bilingual wrapper for headings and <br>-separated cell lines
    #expect(bilingual.contains("<span class=\"plume-bi-tr-wrap\"><span class=\"plume-bi-tr-block\">14 秒内成功</span></span>"))
    // Inline flow sentence must NOT break mid-line with block wrapper
    #expect(bilingual.contains("Click<span class=\"plume-bi-tr-inline\"> · 点击</span> "))
    #expect(bilingual.contains("here<span class=\"plume-bi-tr-inline\"> · 这里</span>"))
    // Unchanged translation ("GitHub, Inc.") must NOT emit duplicate bilingual span
    #expect(bilingual.contains("<p>GitHub, Inc.</p>"))
}

@Test func aiConfigDualProtocolAndCliDecodingWorksCleanly() throws {
    // Legacy AiConfig JSON without new fields must decode cleanly with safe defaults
    let legacyJson = """
    {
      "enabled": true,
      "base_url": "https://sub2api.example.com/v1",
      "model": "gpt-4o-mini",
      "api_key_vault_id": "ai_api_key",
      "target_language": "zh-CN"
    }
    """.data(using: .utf8)!
    let legacy = try JSONDecoder().decode(AiConfig.self, from: legacyJson)
    #expect(legacy.enabled == true)
    #expect(legacy.backend == .api)
    #expect(legacy.apiProtocol == .auto)
    #expect(legacy.reasoningEffort == .defaultValue)
    #expect(legacy.cliPreset == .agy)
    #expect(legacy.cliProtocol == .acpFirst)
    #expect(legacy.cliTimeoutSecs == 90)
    #expect(legacy.outputLanguage == "follow_target")
    #expect(legacy.autoSummarize == false)

    // Full new AiConfig round-trip
    let modern = AiConfig(
        enabled: true,
        backend: .cli,
        apiProtocol: .responses,
        reasoningEffort: .xhigh,
        baseUrl: "https://api.openai.com/v1",
        model: "gpt-5.3-codex",
        apiKeyVaultId: "ai_api_key",
        cliPreset: .codex,
        cliProtocol: .acp,
        cliCommand: "/opt/homebrew/bin/codex",
        cliModel: "o3",
        cliTimeoutSecs: 120,
        targetLanguage: "zh-CN",
        outputLanguage: "zh-CN",
        autoSummarize: true,
        proxy: nil
    )
    let encoded = try JSONEncoder().encode(modern)
    let decoded = try JSONDecoder().decode(AiConfig.self, from: encoded)
    #expect(decoded == modern)

    for locale in AppLanguage.supportedLocaleCodes {
        for backend in AiBackend.allCases {
            #expect(!backend.localizedTitle(localeCode: locale).hasPrefix("settings.ai.backend."))
        }
        for proto in OpenAiProtocol.allCases {
            #expect(!proto.localizedTitle(localeCode: locale).hasPrefix("settings.ai.protocol."))
        }
        for effort in ReasoningEffort.allCases {
            #expect(!effort.localizedTitle(localeCode: locale).hasPrefix("settings.ai.reasoning."))
        }
        for preset in AiCliPreset.allCases {
            #expect(!preset.localizedTitle(localeCode: locale).hasPrefix("settings.ai.cli_preset."))
        }
        for cliProto in AiCliProtocol.allCases {
            #expect(!cliProto.localizedTitle(localeCode: locale).hasPrefix("settings.ai.cli_protocol."))
        }
        for outLang in AiOutputLanguage.allCases {
            #expect(!outLang.localizedTitle(localeCode: locale).hasPrefix("settings.ai.output_language."))
        }
    }
}

@Test func darkModeHtmlAdapterFixesDarkTextAndWhiteBoxesWhilePreservingBrandButtons() {
    let appleLikeHtml = """
    <style>
      .headline { color: #333333; }
      .footer { background-color: #f5f5f7; color: #6e6e73; }
      .brand-link { color: #0070c9; }
    </style>
    <table bgcolor="#ffffff" style="background: #ffffff;">
      <tr>
        <td>
          <h1 style="color: #1d1d1f; font-size: 26px;">已为你的 Apple 账户生成 App 专用密码</h1>
          <p style="color: rgb(51, 51, 51);">你的 Apple 账户已生成密码。</p>
          <a href="https://apple.com" style="background-color: #2da44e; color: #ffffff;">View</a>
        </td>
      </tr>
      <tr bgcolor="#f5f5f7" style="background-color: rgb(245, 245, 247);">
        <td style="color: #555555;">Apple 账户 | 支持 | 隐私政策</td>
      </tr>
    </table>
    """

    let adapted = EmailDarkModeAdapter.adaptHTMLForDarkMode(appleLikeHtml)

    // Near-black/dark-gray neutral text must be lifted for dark-mode legibility
    #expect(!adapted.contains("#1d1d1f"))
    #expect(!adapted.contains("#333333"))
    #expect(!adapted.contains("rgb(51, 51, 51)"))
    #expect(!adapted.contains("#555555"))
    #expect(adapted.contains("#E8EAF0"))

    // Near-white / light-gray neutral backgrounds (both CSS and bgcolor) must be neutralized
    #expect(!adapted.contains("bgcolor=\"#ffffff\""))
    #expect(!adapted.contains("bgcolor=\"#f5f5f7\""))
    #expect(!adapted.contains("background: #ffffff"))
    #expect(!adapted.contains("background-color: #f5f5f7"))
    #expect(!adapted.contains("rgb(245, 245, 247)"))

    // Saturated brand colors (links & green CTA button with white text) must be preserved
    #expect(adapted.contains("#0070c9"))
    #expect(adapted.contains("#2da44e"))
    #expect(adapted.contains("color: #ffffff"))
}

@Test func smartTargetLanguageHandlesDirtyHtmlCommentsAndMixedChineseBrandText() {
    let dirtyGoogleChineseEmail = """
    您与 “X” 共享了一些 Google 账号数据
    掌控您的 Google 账号数据
    fjiabinc@gmail.com
    <!--[if !mso]><!-->
    <table role="presentation" cellpadding="0" cellspacing="0" width="100%" style="background-color:#ffffff;font-family:Roboto,Arial,sans-serif;">
      <tr><td align="center"><a href="https://myaccount.google.com/permissions?utm_source=google-account&utm_medium=email">Manage permissions</a></td></tr>
    </table>
    <!--<![endif]-->
    """

    // Must recognize Chinese despite heavy English HTML/MSO markup and route zh-Hans default -> en
    #expect(EmailTranslationHelper.detectSourceLanguageIdentifier(for: dirtyGoogleChineseEmail) == "zh-Hans")
    #expect(
        EmailTranslationHelper.smartTargetLanguage(
            for: dirtyGoogleChineseEmail,
            preferredDefault: .zhHans
        ) == .en
    )

    // Clean English email still routes to zh-Hans
    let englishEmail = "A week in. One idea worth trying before you close the tab. Hi, a week ago you signed up for Composio."
    #expect(EmailTranslationHelper.detectSourceLanguageIdentifier(for: englishEmail) == "en")
    #expect(
        EmailTranslationHelper.smartTargetLanguage(
            for: englishEmail,
            preferredDefault: .zhHans
        ) == .zhHans
    )
}

@Test func aiHtmlSegmentCodecRoundTripsAndPreservesHtmlLayout() {
    let segments = [
        "CI: All jobs were cancelled",
        "View workflow run",
        "Status",
        "Job",
        "Line 1\nLine 2",
    ]
    let chunks = EmailHtmlTranslator.encodeAiSegmentChunks(
        uniqueTexts: segments,
        maxSegmentsPerChunk: 3,
        maxCharsPerChunk: 500
    )
    #expect(chunks.count == 2)
    #expect(chunks[0].indices == [0, 1, 2])
    #expect(chunks[0].payload.contains("[SEG 0] CI: All jobs were cancelled"))
    #expect(chunks[0].payload.contains("[SEG 1] View workflow run"))
    #expect(chunks[0].payload.contains("[SEG 2] Status"))
    #expect(chunks[1].indices == [3, 4])
    #expect(chunks[1].payload.contains("[SEG 3] Job"))
    #expect(chunks[1].payload.contains("[SEG 4] Line 1\nLine 2"))

    // Decode well-formed and slightly varied AI responses (colon, multiline, leading spaces)
    let aiResponseChunk0 = """
    [SEG 0] CI：所有作业已取消
    [SEG 1]: 查看工作流运行
      [SEG 2] 状态
    """
    let aiResponseChunk1 = """
    [SEG 3] 作业
    [SEG 4] 第一行
    第二行
    """

    var map: [Int: String] = [:]
    for (idx, text) in EmailHtmlTranslator.decodeAiSegmentPayload(aiResponseChunk0, allowedIndices: Set(chunks[0].indices)) {
        map[idx] = text
    }
    for (idx, text) in EmailHtmlTranslator.decodeAiSegmentPayload(aiResponseChunk1, allowedIndices: Set(chunks[1].indices)) {
        map[idx] = text
    }

    #expect(map[0] == "CI：所有作业已取消")
    #expect(map[1] == "查看工作流运行")
    #expect(map[2] == "状态")
    #expect(map[3] == "作业")
    #expect(map[4] == "第一行\n第二行")
}

@Test func emailTranslationResultCodableRoundTripPreservesHtmlAndParagraphs() throws {
    let original = EmailTranslationResult(
        messageId: "acc1:INBOX:99",
        engine: .ai,
        sourceLanguageCode: "en",
        targetLanguage: .zhHans,
        translatedSubject: "部署通知",
        paragraphs: [
            TranslatedParagraph(id: 0, original: "Build succeeded.", translated: "构建成功。"),
        ],
        translatedHtml: "<div>构建成功。</div>",
        bilingualHtml: "<div>Build succeeded.<span class=\"plume-bi-tr-wrap\">构建成功。</span></div>"
    )
    let data = try JSONEncoder().encode(original)
    let decoded = try JSONDecoder().decode(EmailTranslationResult.self, from: data)
    #expect(decoded == original)
}

@Test func autoTranslateForeignEmailDetectionMatchesOnlyForeignProse() {
    let englishMail = "Hi team, we moved the release review to Thursday afternoon. Please confirm your availability."
    let japaneseMail = "お疲れ様です。明日の会議資料を添付しましたのでご確認ください。"
    let chineseMail = "你好，明天的产品评审会已调整至下午三点，请准时参加。"
    let traditionalChineseMail = "您好，這是您本月的帳單明細，請於本週五前確認。"
    let numericOnly = "123456 https://example.com"

    #expect(EmailTranslationHelper.shouldAutoTranslateForeign(text: englishMail, nativeTarget: .zhHans) == true)
    #expect(EmailTranslationHelper.shouldAutoTranslateForeign(text: japaneseMail, nativeTarget: .zhHans) == true)
    #expect(EmailTranslationHelper.shouldAutoTranslateForeign(text: chineseMail, nativeTarget: .zhHans) == false)
    #expect(EmailTranslationHelper.shouldAutoTranslateForeign(text: traditionalChineseMail, nativeTarget: .zhHans) == false)

    #expect(EmailTranslationHelper.shouldAutoTranslateForeign(text: chineseMail, nativeTarget: .en) == true)
    #expect(EmailTranslationHelper.shouldAutoTranslateForeign(text: englishMail, nativeTarget: .en) == false)
    #expect(EmailTranslationHelper.shouldAutoTranslateForeign(text: numericOnly, nativeTarget: .zhHans) == false)
    #expect(EmailTranslationHelper.shouldAutoTranslateForeign(text: "", nativeTarget: .zhHans) == false)
}

@Test func aiTodoSnoozeDateParserHandlesChineseEnglishAndFallbackHints() {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!
    // Monday, 2026-06-15 10:00 UTC
    let now = calendar.date(from: DateComponents(year: 2026, month: 6, day: 15, hour: 10, minute: 0))!

    func expected(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 6, day: day, hour: hour, minute: minute))!
    }

    // Today with explicit clock time
    #expect(AiTodoSnoozeHelper.suggestedSnoozeDate(forDueHint: "今天 18:00", now: now, calendar: calendar) == expected(15, 18, 0))
    // Past clock time today rolls to tomorrow
    #expect(AiTodoSnoozeHelper.suggestedSnoozeDate(forDueHint: "今天 08:30", now: now, calendar: calendar) == expected(16, 8, 30))
    // Tomorrow default 09:00 and explicit clock
    #expect(AiTodoSnoozeHelper.suggestedSnoozeDate(forDueHint: "明天", now: now, calendar: calendar) == expected(16, 9, 0))
    #expect(AiTodoSnoozeHelper.suggestedSnoozeDate(forDueHint: "Tomorrow 2:30 PM", now: now, calendar: calendar) == expected(16, 14, 30))
    // Relative hours
    #expect(AiTodoSnoozeHelper.suggestedSnoozeDate(forDueHint: "in 3 hours", now: now, calendar: calendar) == expected(15, 13, 0))
    #expect(AiTodoSnoozeHelper.suggestedSnoozeDate(forDueHint: "2小时后", now: now, calendar: calendar) == expected(15, 12, 0))
    // Weekday (2026-06-15 is Monday -> Thursday is 2026-06-18)
    #expect(AiTodoSnoozeHelper.suggestedSnoozeDate(forDueHint: "本周四 15:00", now: now, calendar: calendar) == expected(18, 15, 0))
    #expect(AiTodoSnoozeHelper.suggestedSnoozeDate(forDueHint: "Friday", now: now, calendar: calendar) == expected(19, 9, 0))
    // ISO date
    #expect(AiTodoSnoozeHelper.suggestedSnoozeDate(forDueHint: "2026-06-22", now: now, calendar: calendar) == expected(22, 9, 0))
    // Fallback when nil / unrecognized: before 17:00 -> now + 2h; after 17:00 -> tomorrow 09:00
    #expect(AiTodoSnoozeHelper.suggestedSnoozeDate(forDueHint: nil, now: now, calendar: calendar) == expected(15, 12, 0))
    let eveningNow = calendar.date(from: DateComponents(year: 2026, month: 6, day: 15, hour: 19, minute: 0))!
    #expect(AiTodoSnoozeHelper.suggestedSnoozeDate(forDueHint: "ASAP", now: eveningNow, calendar: calendar) == expected(16, 9, 0))
}

@Test func translationModeCycleAndDraftIntentPresetsWorkCleanly() {
    #expect(TranslationDisplayMode.translated.nextCycledMode == .bilingual)
    #expect(TranslationDisplayMode.bilingual.nextCycledMode == .original)
    #expect(TranslationDisplayMode.original.nextCycledMode == .translated)

    for locale in AppLanguage.supportedLocaleCodes {
        for preset in AiDraftIntentPreset.allCases {
            #expect(!preset.localizedTitle(localeCode: locale).hasPrefix("ai.draft_intent."))
        }
    }
    #expect(AiDraftIntentPreset.confirm.instructionPrompt != nil)
    #expect(AiDraftIntentPreset.reschedule.instructionPrompt != nil)
    #expect(AiDraftIntentPreset.decline.instructionPrompt != nil)
    #expect(AiDraftIntentPreset.auto.instructionPrompt == nil)
}

@Test func plumeApiClientUnixSocketRoundTripsTranslationCacheAndDraftReplyInstruction() async throws {
    let sockPath = "/tmp/plume-client-\(UUID().uuidString.prefix(8)).sock"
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

    final class Box: @unchecked Sendable {
        var requests: [[String: Any]] = []
        var cache: [String: String] = [:]
    }
    let box = Box()

    let serverTask = startDedicatedThread {
        for _ in 0..<3 {
            let conn = Darwin.accept(listenFd, nil, nil)
            if conn < 0 { break }
            defer { Darwin.close(conn) }

            var raw = Data()
            var chunk = [UInt8](repeating: 0, count: 4096)
            while true {
                let n = Darwin.read(conn, &chunk, chunk.count)
                if n <= 0 { break }
                raw.append(contentsOf: chunk[0..<n])
                if raw.contains(0x0A) { break }
            }
            guard let lineData = (raw.split(separator: 0x0A) as [Data]).first.map(Data.init),
                  let reqObj = try? JSONSerialization.jsonObject(with: lineData) as? [String: Any],
                  let id = reqObj["id"] as? String,
                  let method = reqObj["method"] as? String,
                  let params = reqObj["params"] as? [String: Any] else {
                continue
            }
            box.requests.append(reqObj)

            let resultObj: [String: Any]
            switch method {
            case "translation.cache_set":
                if let k = params["key"] as? String, let v = params["content_json"] as? String {
                    box.cache[k] = v
                }
                resultObj = ["ok": true]
            case "translation.cache_get":
                let k = params["key"] as? String ?? ""
                resultObj = ["content_json": box.cache[k] ?? NSNull()]
            case "ai.draft_reply":
                let instr = params["instruction"] as? String ?? ""
                resultObj = [
                    "subject": "Re: Launch Sync",
                    "body": "Drafted with: \(instr)",
                ]
            default:
                resultObj = [:]
            }
            let respObj: [String: Any] = ["id": id, "result": resultObj]
            if var respData = try? JSONSerialization.data(withJSONObject: respObj) {
                respData.append(0x0A)
                _ = respData.withUnsafeBytes { ptr in
                    Darwin.write(conn, ptr.baseAddress, respData.count)
                }
            }
        }
    }

    let client = PlumeAPIClient(config: .localSocket(path: sockPath))
    let cacheKey = "acc:INBOX:7|ai|zh-Hans"
    let payload = #"{"translatedSubject":"测试"}"#

    try await client.setTranslationCache(key: cacheKey, contentJson: payload)
    let fetched = try await client.getTranslationCache(key: cacheKey)
    #expect(fetched == payload)

    let draft = try await client.aiDraftReply(
        messageId: "acc:INBOX:7",
        instruction: "接受邀请并询问议程",
        outputLanguage: "zh-CN"
    )
    #expect(draft.subject == "Re: Launch Sync")
    #expect(draft.body == "Drafted with: 接受邀请并询问议程")

    await serverTask.value
    #expect(box.requests.count == 3)
    let draftParams = box.requests[2]["params"] as? [String: Any]
    #expect(draftParams?["message_id"] as? String == "acc:INBOX:7")
    #expect(draftParams?["instruction"] as? String == "接受邀请并询问议程")
    #expect(draftParams?["output_language"] as? String == "zh-CN")
}

@Test func decodeAiStreamDaemonEventsCoversDeltaCompletedAndError() throws {
    let deltaJson = """
    {"type":"ai_stream_delta","stream_id":"s-1","message_id":"acc:INBOX:42","kind":"summarize","delta":"Budget approved"}
    """.data(using: .utf8)!
    if case let .aiStreamDelta(streamId, messageId, kind, delta) = DaemonEvent.decode(from: deltaJson) {
        #expect(streamId == "s-1")
        #expect(messageId == "acc:INBOX:42")
        #expect(kind == "summarize")
        #expect(delta == "Budget approved")
    } else {
        Issue.record("Expected aiStreamDelta event")
    }

    let summaryCompletedJson = """
    {"type":"ai_stream_completed","stream_id":"s-1","message_id":"acc:INBOX:42","kind":"summarize","result":{"tldr":"Budget approved","bullet_points":["Hire 2 engineers","Ship in Q3"]}}
    """.data(using: .utf8)!
    if case let .aiStreamCompleted(streamId, messageId, kind, summaryResult, draftResult) = DaemonEvent.decode(from: summaryCompletedJson) {
        #expect(streamId == "s-1")
        #expect(messageId == "acc:INBOX:42")
        #expect(kind == "summarize")
        #expect(summaryResult?.tldr == "Budget approved")
        #expect(summaryResult?.bulletPoints == ["Hire 2 engineers", "Ship in Q3"])
        #expect(draftResult == nil)
    } else {
        Issue.record("Expected aiStreamCompleted event for summarize")
    }

    let draftCompletedJson = """
    {"type":"ai_stream_completed","stream_id":"s-2","message_id":"acc:INBOX:99","kind":"draft_reply","result":{"subject":"Re: Launch Review","body":"Tuesday 10:00 AM works great."}}
    """.data(using: .utf8)!
    if case let .aiStreamCompleted(streamId, messageId, kind, summaryResult, draftResult) = DaemonEvent.decode(from: draftCompletedJson) {
        #expect(streamId == "s-2")
        #expect(messageId == "acc:INBOX:99")
        #expect(kind == "draft_reply")
        #expect(summaryResult == nil)
        #expect(draftResult?.subject == "Re: Launch Review")
        #expect(draftResult?.body == "Tuesday 10:00 AM works great.")
    } else {
        Issue.record("Expected aiStreamCompleted event for draft_reply")
    }

    let canceledErrJson = """
    {"type":"ai_stream_error","stream_id":"s-2","message_id":"acc:INBOX:99","kind":"draft_reply","error":"Stream canceled","canceled":true}
    """.data(using: .utf8)!
    if case let .aiStreamError(streamId, messageId, kind, error, canceled) = DaemonEvent.decode(from: canceledErrJson) {
        #expect(streamId == "s-2")
        #expect(messageId == "acc:INBOX:99")
        #expect(kind == "draft_reply")
        #expect(error == "Stream canceled")
        #expect(canceled == true)
    } else {
        Issue.record("Expected aiStreamError (canceled=true) event")
    }

    let failedErrJson = """
    {"type":"ai_stream_error","stream_id":"s-3","message_id":"acc:INBOX:7","kind":"summarize","error":"Upstream 502","canceled":false}
    """.data(using: .utf8)!
    if case let .aiStreamError(streamId, messageId, kind, error, canceled) = DaemonEvent.decode(from: failedErrJson) {
        #expect(streamId == "s-3")
        #expect(messageId == "acc:INBOX:7")
        #expect(kind == "summarize")
        #expect(error == "Upstream 502")
        #expect(canceled == false)
    } else {
        Issue.record("Expected aiStreamError (canceled=false) event")
    }
}

@Test func aiStreamingSummaryParserHandlesProgressiveEditorialLines() {
    // 1. Partial single-line text (token #1)
    let partial = AiStreamingSummaryParser.parse("Release review moved to Tuesday")
    #expect(partial.tldr == "Release review moved to Tuesday")
    #expect(partial.bulletPoints.isEmpty)

    // 2. Multi-line TL;DR prefix + mixed bullet markers
    let editorial = """
    TL;DR: Q3 budget is approved with two action items.
    - Hire two senior engineers
    * Lock launch checklist before Thursday
    • Confirm announcement copy
    -
    """
    let parsedEditorial = AiStreamingSummaryParser.parse(editorial)
    #expect(parsedEditorial.tldr == "Q3 budget is approved with two action items.")
    #expect(parsedEditorial.bulletPoints == [
        "Hire two senior engineers",
        "Lock launch checklist before Thursday",
        "Confirm announcement copy",
    ])

    // 3. Chinese 摘要： prefix stripping
    let zh = """
    摘要：发件人希望确认周二上午十点的发布评审时间。
    - 核心交付项已完成验收
    - 周四前确认回滚方案
    """
    let parsedZh = AiStreamingSummaryParser.parse(zh)
    #expect(parsedZh.tldr == "发件人希望确认周二上午十点的发布评审时间。")
    #expect(parsedZh.bulletPoints == [
        "核心交付项已完成验收",
        "周四前确认回滚方案",
    ])

    // 4. Empty / whitespace input
    let empty = AiStreamingSummaryParser.parse("   \n\t  ")
    #expect(empty.tldr.isEmpty)
    #expect(empty.bulletPoints.isEmpty)

    // 5. Numbered list prefixes (1. / 2) / 1、) and plain non-empty takeaway lines
    let numbered = """
    Launch readiness check complete.
    1. Deploy staging build tonight
    2) Verify webhook signatures
    3、Notify customer success team
    Follow up with legal tomorrow
    1.
    2)
    """
    let parsedNumbered = AiStreamingSummaryParser.parse(numbered)
    #expect(parsedNumbered.tldr == "Launch readiness check complete.")
    #expect(parsedNumbered.bulletPoints == [
        "Deploy staging build tonight",
        "Verify webhook signatures",
        "Notify customer success team",
        "Follow up with legal tomorrow",
    ])
}

@Test func plumeApiClientUnixSocketRoundTripsAiStreamingContract() async throws {
    let sockPath = "/tmp/plume-aistream-\(UUID().uuidString.prefix(8)).sock"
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

    final class Box: @unchecked Sendable {
        var requests: [[String: Any]] = []
    }
    let box = Box()

    let serverTask = startDedicatedThread {
        for _ in 0..<4 {
            let conn = Darwin.accept(listenFd, nil, nil)
            if conn < 0 { break }
            defer { Darwin.close(conn) }

            var raw = Data()
            var chunk = [UInt8](repeating: 0, count: 4096)
            while true {
                let n = Darwin.read(conn, &chunk, chunk.count)
                if n <= 0 { break }
                raw.append(contentsOf: chunk[0..<n])
                if raw.contains(0x0A) { break }
            }
            guard let lineData = (raw.split(separator: 0x0A) as [Data]).first.map(Data.init),
                  let reqObj = try? JSONSerialization.jsonObject(with: lineData) as? [String: Any],
                  let id = reqObj["id"] as? String,
                  let method = reqObj["method"] as? String else {
                continue
            }
            let params = reqObj["params"] as? [String: Any] ?? [:]
            box.requests.append(reqObj)

            let resultObj: [String: Any]
            switch method {
            case "ai.summarize_stream":
                let mid = params["message_id"] as? String ?? ""
                let sid = params["stream_id"] as? String ?? "server-sid"
                if mid == "acc:INBOX:cached" {
                    resultObj = [
                        "stream_id": sid,
                        "cached": [
                            "tldr": "Cached summary",
                            "bullet_points": ["Instant load"],
                        ],
                    ]
                } else {
                    resultObj = [
                        "stream_id": sid,
                        "cached": NSNull(),
                    ]
                }
            case "ai.draft_reply_stream":
                let sid = params["stream_id"] as? String ?? "draft-sid"
                resultObj = [
                    "stream_id": sid,
                    "subject": "Re: Launch Sync",
                ]
            case "ai.cancel_stream":
                resultObj = [
                    "canceled": true,
                ]
            default:
                resultObj = [:]
            }

            let respObj: [String: Any] = ["id": id, "result": resultObj]
            if var respData = try? JSONSerialization.data(withJSONObject: respObj) {
                respData.append(0x0A)
                _ = respData.withUnsafeBytes { ptr in
                    Darwin.write(conn, ptr.baseAddress, respData.count)
                }
            }
        }
    }

    let client = PlumeAPIClient(config: .localSocket(path: sockPath))

    // 1. Cached summarize stream
    let cachedRes = try await client.aiSummarizeStream(
        messageId: "acc:INBOX:cached",
        outputLanguage: "en",
        streamId: "sid-cached"
    )
    #expect(cachedRes.streamId == "sid-cached")
    #expect(cachedRes.cached == AiSummaryResult(tldr: "Cached summary", bulletPoints: ["Instant load"]))

    // 2. Live summarize stream
    let liveRes = try await client.aiSummarizeStream(
        messageId: "acc:INBOX:live",
        outputLanguage: "zh-CN",
        streamId: "sid-live"
    )
    #expect(liveRes.streamId == "sid-live")
    #expect(liveRes.cached == nil)

    // 3. Draft reply stream
    let draftRes = try await client.aiDraftReplyStream(
        messageId: "acc:INBOX:live",
        instruction: "Confirm Tuesday 10:00",
        outputLanguage: "en",
        streamId: "sid-draft"
    )
    #expect(draftRes.streamId == "sid-draft")
    #expect(draftRes.subject == "Re: Launch Sync")

    // 4. Cancel stream
    let cancelRes = try await client.aiCancelStream(streamId: "sid-draft")
    #expect(cancelRes.canceled == true)

    await serverTask.value
    #expect(box.requests.count == 4)
    #expect(box.requests.map { $0["method"] as? String } == [
        "ai.summarize_stream",
        "ai.summarize_stream",
        "ai.draft_reply_stream",
        "ai.cancel_stream",
    ])
    let draftParams = box.requests[2]["params"] as? [String: Any]
    #expect(draftParams?["message_id"] as? String == "acc:INBOX:live")
    #expect(draftParams?["instruction"] as? String == "Confirm Tuesday 10:00")
    #expect(draftParams?["output_language"] as? String == "en")
    #expect(draftParams?["stream_id"] as? String == "sid-draft")
    let cancelParams = box.requests[3]["params"] as? [String: Any]
    #expect(cancelParams?["stream_id"] as? String == "sid-draft")
}

@Test func darkReader2LiftsDarkNavyNeutralizesLightGradientsAndDetectsBakedPaper() {
    // 1. Dark navy / slate brand text (#0F2342, #1E293B, navy) is lifted for dark contrast
    let commercialHtml = """
    <div style="color: #0F2342; background: linear-gradient(90deg, #FFFFFF, #F2F6FF);">
      <p style="color: navy;">如果您有任何疑问</p>
      <div style="background-color: #F4F7FF; color: #1E293B;">400-859-9576</div>
    </div>
    """
    let adapted = EmailDarkModeAdapter.adaptHTMLForDarkMode(commercialHtml)
    #expect(!adapted.contains("#0F2342"))
    #expect(!adapted.contains("#1E293B"))
    #expect(!adapted.lowercased().contains("color: navy"))
    #expect(!adapted.contains("linear-gradient(90deg, #FFFFFF, #F2F6FF)"))
    #expect(adapted.contains("rgba(255, 255, 255, 0.055)"))

    // 2. Baked background-image container triggers Auto Light Paper; simple OTP HTML does not
    let photonStyleHtml = """
    <div style="background-image: url('https://cdn.photonpay.com/footer-card.png'); color: #0F2342;">
      欢迎点击官方客服
    </div>
    """
    #expect(EmailDarkModeAdapter.recommendsLightPaper(html: photonStyleHtml))

    let simpleOtpHtml = """
    <div style="font-family: -apple-system, sans-serif;">
      <h2>Verify your device</h2>
      <p>Verification code: 482910</p>
    </div>
    """
    #expect(!EmailDarkModeAdapter.recommendsLightPaper(html: simpleOtpHtml))
}
