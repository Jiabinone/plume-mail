import Foundation
import PlumeModels

/// Pure-Foundation batch planner, `[SEG N]` codec, language detector, and `--demo`
/// bilingual fixture mapper for Inbox List Inline Translation.
public enum ListTranslationEngine: Sendable {
    public static let maxVisibleMessagesPerSync = 24
    public static let maxMessagesPerBatch = 6

    public static func detectedSourceLanguage(for message: MessageSummary) -> String? {
        let sample = [message.subject, message.snippet]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
        guard !sample.isEmpty else { return nil }
        return EmailTranslationHelper.detectSourceLanguageIdentifier(for: sample)
    }

    /// Returns `true` when the message's subject+snippet is confidently detected in a language
    /// different from `target`, avoiding unnecessary AI requests for native-language rows.
    public static func needsTranslation(
        message: MessageSummary,
        target: TranslationTargetLanguage
    ) -> Bool {
        guard let sourceId = detectedSourceLanguage(for: message) else {
            return false
        }
        if target == .zhHans && (sourceId == "zh-Hans" || sourceId == "zh-Hant") {
            return false
        }
        return sourceId != target.rawValue
    }

    /// Picks up to `limit` foreign messages from the current visible list in display order.
    public static func selectPendingMessages(
        _ messages: [MessageSummary],
        target: TranslationTargetLanguage,
        limit: Int = maxVisibleMessagesPerSync
    ) -> [MessageSummary] {
        guard limit > 0 else { return [] }
        var selected: [MessageSummary] = []
        selected.reserveCapacity(min(limit, messages.count))
        for msg in messages {
            if needsTranslation(message: msg, target: target) {
                selected.append(msg)
                if selected.count >= limit {
                    break
                }
            }
        }
        return selected
    }

    /// Splits messages into chunks of at most `batchSize` (default 6, yielding <= 12 `[SEG N]` lines).
    public static func chunkMessages(
        _ messages: [MessageSummary],
        batchSize: Int = maxMessagesPerBatch
    ) -> [[MessageSummary]] {
        let size = max(1, batchSize)
        guard !messages.isEmpty else { return [] }
        var chunks: [[MessageSummary]] = []
        chunks.reserveCapacity((messages.count + size - 1) / size)
        var idx = 0
        while idx < messages.count {
            let end = min(idx + size, messages.count)
            chunks.append(Array(messages[idx..<end]))
            idx = end
        }
        return chunks
    }

    /// Encodes batch items into `[SEG 0] ...` lines and records each segment index's ownership.
    public static func encodeBatchPayload(
        items: [ListTranslationBatchItem]
    ) -> (payload: String, indexMap: [Int: (messageId: String, isSubject: Bool)]) {
        var lines: [String] = []
        var indexMap: [Int: (messageId: String, isSubject: Bool)] = [:]
        var segIndex = 0

        for item in items {
            let cleanSubject = normalizeSingleLine(item.subject)
            if !cleanSubject.isEmpty {
                lines.append("[SEG \(segIndex)] \(cleanSubject)")
                indexMap[segIndex] = (messageId: item.messageId, isSubject: true)
                segIndex += 1
            }

            let cleanSnippet = normalizeSingleLine(item.snippet)
            if !cleanSnippet.isEmpty {
                lines.append("[SEG \(segIndex)] \(cleanSnippet)")
                indexMap[segIndex] = (messageId: item.messageId, isSubject: false)
                segIndex += 1
            }
        }

        return (lines.joined(separator: "\n"), indexMap)
    }

    /// Decodes LLM `[SEG N]` output back into per-message `ListRowTranslation` rows.
    public static func decodeBatchPayload(
        _ rawPayload: String,
        indexMap: [Int: (messageId: String, isSubject: Bool)],
        target: TranslationTargetLanguage,
        sources: [String: String] = [:],
        originalsById: [String: ListTranslationBatchItem] = [:]
    ) -> [ListRowTranslation] {
        guard !indexMap.isEmpty else { return [] }
        let decoded = EmailHtmlTranslator.decodeAiSegmentPayload(
            rawPayload,
            allowedIndices: Set(indexMap.keys)
        )
        guard !decoded.isEmpty else { return [] }

        var orderedIds: [String] = []
        var seenIds: Set<String> = []
        var subjectById: [String: String] = [:]
        var snippetById: [String: String] = [:]

        for segIndex in indexMap.keys.sorted() {
            guard let mapping = indexMap[segIndex] else { continue }
            if seenIds.insert(mapping.messageId).inserted {
                orderedIds.append(mapping.messageId)
            }
            guard let text = decoded[segIndex]?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !text.isEmpty else {
                continue
            }
            if mapping.isSubject {
                subjectById[mapping.messageId] = text
            } else {
                snippetById[mapping.messageId] = text
            }
        }

        var results: [ListRowTranslation] = []
        results.reserveCapacity(orderedIds.count)
        for messageId in orderedIds {
            let translatedSubj = subjectById[messageId]
            let translatedSnip = snippetById[messageId]
            guard translatedSubj != nil || translatedSnip != nil else { continue }

            let fallbackSubj = originalsById[messageId].map { normalizeSingleLine($0.subject) } ?? ""
            let fallbackSnip = originalsById[messageId].map { normalizeSingleLine($0.snippet) } ?? ""

            results.append(
                ListRowTranslation(
                    messageId: messageId,
                    targetLanguage: target,
                    sourceLanguageCode: sources[messageId],
                    translatedSubject: translatedSubj ?? fallbackSubj,
                    translatedSnippet: translatedSnip ?? fallbackSnip
                )
            )
        }
        return results
    }

    /// High-quality local bilingual fixtures for `--demo` mode when real AI is not enabled.
    public static func demoTranslations(
        for messages: [MessageSummary],
        target: TranslationTargetLanguage
    ) -> [ListRowTranslation] {
        var rows: [ListRowTranslation] = []
        for msg in messages {
            guard needsTranslation(message: msg, target: target) else { continue }
            let sourceLang = detectedSourceLanguage(for: msg)
            if let mapped = demoFixture(for: msg, target: target) {
                rows.append(
                    ListRowTranslation(
                        messageId: msg.id,
                        targetLanguage: target,
                        sourceLanguageCode: sourceLang,
                        translatedSubject: mapped.subject,
                        translatedSnippet: mapped.snippet
                    )
                )
            }
        }
        return rows
    }

    private static func normalizeSingleLine(_ text: String) -> String {
        text
            .replacingOccurrences(of: "\r\n", with: " ")
            .replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func demoFixture(
        for message: MessageSummary,
        target: TranslationTargetLanguage
    ) -> (subject: String, snippet: String)? {
        switch target {
        case .zhHans:
            if let entry = demoZhByMessageId[message.id] {
                return entry
            }
            return demoZhBySubject[message.subject]
        case .en:
            if let entry = demoEnByMessageId[message.id] {
                return entry
            }
            return demoEnBySubject[message.subject]
        case .ja:
            if let entry = demoJaByMessageId[message.id] {
                return entry
            }
            return nil
        default:
            return nil
        }
    }

    private static let demoZhByMessageId: [String: (subject: String, snippet: String)] = [
        "gmail:INBOX:101": (
            "[GitHub] 请验证您的设备",
            "检测到一次新的登录尝试，需要进一步验证。验证码：482910（15 分钟内有效）。"
        ),
        "gmail:INBOX:102": (
            "Interface Craft #148 — 打造流畅的原生 macOS 应用",
            "为什么临界阻尼弹簧、视觉光学字号与零延迟直接交互，定义了真正出色的桌面软件。"
        ),
        "gmail:Archive:1102": (
            "Interface Craft #148 — 打造流畅的原生 macOS 应用",
            "为什么临界阻尼弹簧、视觉光学字号与零延迟直接交互，定义了真正出色的桌面软件。"
        ),
        "icloud:INBOX:301": (
            "验证您的 Apple 账户",
            "输入此验证码以继续操作：839201"
        ),
        "gmail:INBOX:105": (
            "限时闪购：极简桌面配件全场 65 折",
            "专属优惠：今晚活动结束前结账使用优惠码 DESK35 即可享折扣。随时可退订。"
        ),
        "gmail:INBOX:106": (
            "Cloud Weekly #214 — 零停机 SQLite WAL 分片与边缘 KV",
            "本周精选：在边缘节点运行 SQLite WAL、Rust 异步取消常见陷阱以及 FinOps 性能基准。"
        ),
        "gmail:INBOX:107": (
            "Cloud Weekly #213 — OpenTelemetry 成本陷阱与 eBPF 链路追踪",
            "高基数追踪标签如何推高可观测性账单，以及 eBPF 尾部采样如何帮助降本。"
        ),
        "gmail:INBOX:108": (
            "Cloud Weekly #212 — 80 毫秒以内的容器冷启动优化",
            "OCI 镜像层懒加载、Firecracker 快照恢复与冷启动性能分析实战。"
        ),
        "gmail:INBOX:109": (
            "需要处理：检测到异常的 PayPal 登录尝试",
            "我们检测到您的 PayPal 账户存在异常登录尝试。请在 24 小时内验证身份以避免临时受限。"
        ),
        "work:INBOX:206": (
            "[plume-mail] 运行失败：CI - main (7f3a1c2)",
            "main 分支上的 CI 工作流运行失败。点击查看工作流运行与 cargo test 日志。"
        ),
        "work:INBOX:203": (
            "Q1 云基础设施续约报价单",
            "随信附上您的 Q1 专属 ARM64 集群续约报价单。已延后至明天上午处理。"
        ),
        "work:Sent:204": (
            "面向外部智能体的 API 契约提案",
            "Hi David，分享 Plume 守护进程集成的 JSON-RPC + SSE 契约方案，欢迎反馈建议。"
        ),
        "work:Drafts:205": (
            "Plume v0.1 发布说明（草稿）",
            "重点亮点：更快的统一收件箱同步、精简的 Mac 界面、一键复制验证码、撤销发送与稍后处理。"
        ),
        "gmail:INBOX:110": (
            "您的 2026 年 12 月 Stripe 收据",
            "感谢您支付 $49.00。随信附上 PDF 收据及 Q4 发布资源归档包。"
        ),
        "icloud:INBOX:303": (
            "航班确认 NH860 上海浦东 → 东京羽田（预订号：PL9K4M）",
            "您的全日空 NH860 航班（上海浦东 PVG → 东京羽田 HND）已确认。确认码：PL9K4M。"
        ),
        "work:INBOX:209": (
            "API 限流与 Webhook 重试契约确认",
            "能否确认 Webhook 重试退避上限设为 15 分钟是否符合你们守护进程的需求？"
        ),
        "work:INBOX:210": (
            "年度供应商主服务协议（MSA）续签 — 可选补充条款",
            "想确认一下贵团队今年续签是否需要增加可选的数据驻留补充条款。"
        ),
        "work:INBOX:211": (
            "关于 Plume Studio 获客线索流程的简短沟通",
            "Hi Jiabin — 注意到 Plume Studio 正在扩大原生 macOS 工程团队。周二方便聊 15 分钟吗？"
        ),
        "gmail:INBOX:112": (
            "Crafting Systems #48 — 本地优先 SQLite 引擎与原生 UI 工艺",
            "聚焦零卡顿 macOS 渲染、SQLite WAL 压缩与克制软件设计的独立技术周刊。"
        ),
        "work:INBOX:212": (
            "资深 Rust 系统工程师 — 创始团队（远程）",
            "Hi Jiabin，就一家 A 轮开发者工具团队的资深 Rust + macOS 系统工程师岗位与您联系。"
        ),
        "gmail:INBOX:113": (
            "回复：Q1 发布媒体资料包 — 18:00 前最终定稿",
            "附上最终版新闻稿文案与客户引语，已延后至今日晚些时候做最终审阅。"
        ),
        "icloud:INBOX:304": (
            "年度租约续签方案（请于下周五前确认）",
            "请在下周五前查看您的 12 个月续租条款与车位方案。已延后至本周晚些时候处理。"
        ),
    ]

    private static let demoZhBySubject: [String: (subject: String, snippet: String)] = [
        "[GitHub] Please verify your device": (
            "[GitHub] 请验证您的设备",
            "检测到一次新的登录尝试，需要进一步验证。验证码：482910（15 分钟内有效）。"
        ),
        "Your Stripe receipt for December 2026": (
            "您的 2026 年 12 月 Stripe 收据",
            "感谢您支付 $49.00。随信附上 PDF 收据及 Q4 发布资源归档包。"
        ),
    ]

    private static let demoEnByMessageId: [String: (subject: String, snippet: String)] = [
        "work:INBOX:207": (
            "Invitation: Q1 Product Architecture Review",
            "Invited to Q1 Architecture Review · Tomorrow 14:00–15:00 (Asia/Shanghai) · Shanghai R&D 5F / Zoom"
        ),
        "work:INBOX:201": (
            "Re: Plume macOS Native Client Visual & Interaction Sign-Off",
            "The 3-pane frosted layout and OTP pill feel crisp and restrained. Updated icon specs and shortcut table attached—confirm before 4 PM?"
        ),
        "work:INBOX:200": (
            "Plume macOS Native Client Visual & Interaction Sign-Off",
            "Compiled the initial macOS SwiftUI UI audit checklist covering light/dark contrast, type hierarchy, and shortcut reachability."
        ),
        "work:INBOX:202": (
            "[Alibaba Cloud] Sign-In Verification Code",
            "Your verification code is 739204, valid for 5 minutes. Do not share this code with anyone."
        ),
        "gmail:INBOX:103": (
            "Weekend Hike + Coffee Route Confirmation",
            "Does departing at 9:00 AM Saturday work? We can meet at the pour-over café at the trailhead and chat about your Rust project."
        ),
        "gmail:INBOX:104": (
            "Navicat Year-End Appreciation Sale | 30% Off Perpetual Licenses",
            "Limited-time year-end offer: save 30% on new perpetual licenses! Unsubscribe anytime if you no longer wish to receive promos."
        ),
        "gmail:Archive:1104": (
            "Navicat Year-End Appreciation Sale | 30% Off Perpetual Licenses",
            "Limited-time year-end offer: save 30% on new perpetual licenses! Unsubscribe anytime if you no longer wish to receive promos."
        ),
        "gmail:INBOX:111": (
            "PhotonPay Service Agreement Update Notice",
            "Thank you for your continued trust. Updated terms take effect on January 5, 2027—please review them at your convenience."
        ),
        "icloud:INBOX:302": (
            "Shipping Notification: Your Apple Studio Display Order",
            "Your order has shipped via SF Express (Tracking: SF1482903371625) and is expected to arrive tomorrow."
        ),
    ]

    private static let demoEnBySubject: [String: (subject: String, snippet: String)] = [
        "【阿里云】登录验证码通知": (
            "[Alibaba Cloud] Sign-In Verification Code",
            "Your verification code is 739204, valid for 5 minutes. Do not share this code with anyone."
        ),
        "光子易协议更新通知": (
            "PhotonPay Service Agreement Update Notice",
            "Thank you for your continued trust. Updated terms take effect on January 5, 2027—please review them at your convenience."
        ),
    ]

    private static let demoJaByMessageId: [String: (subject: String, snippet: String)] = [
        "work:INBOX:207": (
            "招待：Q1 プロダクトアーキテクチャレビュー",
            "Q1 アーキテクチャレビューへのご招待 · 明日 14:00–15:00 (Asia/Shanghai) · 上海 R&D 5F / Zoom"
        ),
        "gmail:INBOX:101": (
            "[GitHub] デバイスの確認をお願いします",
            "新しいサインイン試行を検出しました。確認コード：482910（15分間有効）。"
        ),
        "icloud:INBOX:303": (
            "搭乗予約確認 NH860 上海浦東 → 東京羽田（予約番号：PL9K4M）",
            "ANA NH860便（上海浦東 PVG → 東京羽田 HND）のご予約が確定しました。確認コード：PL9K4M。"
        ),
    ]
}
