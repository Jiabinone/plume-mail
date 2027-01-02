import Foundation
import Observation

/// Persistent local store for saved bilingual business expressions, idioms, and reusable templates.
/// Isolates `--demo` pre-seeded expressions in memory so real user data on disk is never modified.
@Observable
@MainActor
package final class BilingualPhrasebookStore {
    package static let shared = BilingualPhrasebookStore()

    package var entries: [BilingualPhraseEntry] = []
    package private(set) var isDemoIsolated: Bool = false

    private var hasSeededDemo: Bool = false
    private var seededDemoIsZh: Bool? = nil

    package init() {
        loadFromDisk()
    }

    package var favoriteCount: Int {
        entries.filter(\.isFavorite).count
    }

    package func configureForMode(isDemo: Bool, localeCode: String) {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        if isDemo {
            isDemoIsolated = true
            if !hasSeededDemo || seededDemoIsZh != isZh {
                hasSeededDemo = true
                seededDemoIsZh = isZh
                entries = Self.curatedDemoVault(isZh: isZh)
            }
        } else if isDemoIsolated {
            isDemoIsolated = false
            hasSeededDemo = false
            seededDemoIsZh = nil
            loadFromDisk()
        }
    }

    package func isSaved(expression: String) -> Bool {
        let normalized = Self.normalizeKey(expression)
        guard !normalized.isEmpty else { return false }
        return entries.contains { Self.normalizeKey($0.expression) == normalized }
    }

    @discardableResult
    package func save(_ entry: BilingualPhraseEntry) -> BilingualPhraseEntry {
        let trimmedExpr = entry.expression.trimmingCharacters(in: .whitespacesAndNewlines)
        let key = Self.normalizeKey(trimmedExpr)
        var normalizedEntry = entry
        normalizedEntry.expression = trimmedExpr
        normalizedEntry.savedAtTs = Int64(Date().timeIntervalSince1970)

        if let existingIndex = entries.firstIndex(where: { Self.normalizeKey($0.expression) == key }) {
            let existingId = entries[existingIndex].id
            let preservedFavorite = entries[existingIndex].isFavorite || normalizedEntry.isFavorite
            normalizedEntry.id = existingId
            normalizedEntry.isFavorite = preservedFavorite
            entries[existingIndex] = normalizedEntry
        } else {
            entries.insert(normalizedEntry, at: 0)
        }
        persistIfNeeded()
        return normalizedEntry
    }

    package func toggleFavorite(id: String) {
        guard let idx = entries.firstIndex(where: { $0.id == id }) else { return }
        entries[idx].isFavorite.toggle()
        persistIfNeeded()
    }

    package func remove(id: String) {
        entries.removeAll { $0.id == id }
        persistIfNeeded()
    }

    package func filteredEntries(
        query: String,
        register: PhrasebookRegister?,
        favoritesOnly: Bool
    ) -> [BilingualPhraseEntry] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return entries.filter { item in
            if favoritesOnly && !item.isFavorite {
                return false
            }
            if let register, item.register != register {
                return false
            }
            guard !needle.isEmpty else { return true }
            return item.expression.lowercased().contains(needle)
                || item.nativeTranslation.lowercased().contains(needle)
                || item.nuanceExplanation.lowercased().contains(needle)
                || item.usageGuidance.lowercased().contains(needle)
                || item.reusableTemplate.lowercased().contains(needle)
                || item.sourceSubject.lowercased().contains(needle)
                || item.sourceSender.lowercased().contains(needle)
        }
    }

    // MARK: - Persistence

    private static var storageURL: URL? {
        guard let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return nil
        }
        return appSupport
            .appendingPathComponent("PlumeMail", isDirectory: true)
            .appendingPathComponent("bilingual-phrasebook.json", isDirectory: false)
    }

    private func loadFromDisk() {
        guard let url = Self.storageURL,
              FileManager.default.fileExists(atPath: url.path),
              let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode([BilingualPhraseEntry].self, from: data) else {
            entries = []
            return
        }
        entries = decoded
    }

    private func persistIfNeeded() {
        guard !isDemoIsolated, let url = Self.storageURL else { return }
        do {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(entries)
            try data.write(to: url, options: .atomic)
        } catch {
            // Keep in-memory state responsive even if disk write fails in restricted sandboxes.
        }
    }

    private static func normalizeKey(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    // MARK: - Curated Multilingual Demo Vault

    private static func curatedDemoVault(isZh: Bool) -> [BilingualPhraseEntry] {
        let now = Int64(Date().timeIntervalSince1970)
        return [
            BilingualPhraseEntry(
                id: "demo-vault-1",
                expression: "Gentle nudge ahead of Friday's freeze",
                sourceLanguage: "EN",
                nativeTranslation: isZh ? "赶在周五封版/冻结前礼貌提醒一下" : "Polite reminder before Friday's cutoff",
                nuanceExplanation: isZh
                    ? "用“gentle nudge”替代生硬的“urgent reminder”，既传达明确截止压力，又保留合作善意。"
                    : "Softens deadline pressure by framing urgency as a helpful nudge rather than a reprimand.",
                usageGuidance: isZh
                    ? "适用于跨团队审批、发版前确认或对方承诺回复但临近截止的场景。"
                    : "Use 24–48 hours before a release freeze, board cutoff, or sign-off milestone.",
                avoidWhen: isZh
                    ? "已经连续三次催促仍无回应，或涉及违约/SLA 违例追责时，应改用正式书面升级措辞。"
                    : "Avoid after multiple missed deadlines when formal escalation or SLA notice is required.",
                reusableTemplate: "Just a gentle nudge on [deliverable/decision] ahead of [day/time] freeze.",
                exampleSentence: "Sending a gentle nudge ahead of Friday's freeze so design can lock the final copy.",
                exampleTranslation: isZh
                    ? "在周五封版前礼貌跟进一下，方便设计团队锁定终稿文案。"
                    : "Following up politely before Friday's freeze so design can finalize copy.",
                register: .warmFollowUp,
                sourceSubject: "Q3 Launch Readiness & Copy Freeze",
                sourceSender: "Hannah Brooks <hannah@northstar.io>",
                savedAtTs: now - 3600,
                isFavorite: true
            ),
            BilingualPhraseEntry(
                id: "demo-vault-2",
                expression: "お手数をおかけしますが、ご確認のほどよろしくお願いいたします",
                sourceLanguage: "JA",
                nativeTranslation: isZh
                    ? "有劳您抽空核对确认，万分感谢（日语标准商务委婉请求）"
                    : "Sorry for the trouble, and thank you kindly for reviewing",
                nuanceExplanation: isZh
                    ? "日语对外商务邮件的黄金缓冲句，先对占用对方时间致歉，再委婉提出审阅请求，能显著提升日方响应意愿。"
                    : "Classic Japanese keigo cushion acknowledging the recipient's effort before requesting review.",
                usageGuidance: isZh
                    ? "发送报价单、合同修改稿或向日本客户/供应商请求确认时置于正文结尾前。"
                    : "Place immediately before closing when sending proposals, revised contracts, or verification asks to Japanese partners.",
                avoidWhen: isZh
                    ? "对关系极熟的内部同事日常 Slack/短邮件沟通会显得过于疏离客套。"
                    : "Overly formal for casual internal peers; use 「確認お願いします」 internally instead.",
                reusableTemplate: "お手数をおかけしますが、[確認事項/資料名]をご確認のほどよろしくお願いいたします。",
                exampleSentence: "添付の改訂版契約書につきまして、お手数をおかけしますが、ご確認のほどよろしくお願いいたします。",
                exampleTranslation: isZh
                    ? "随信附上修订版合同，有劳您费心审阅确认。"
                    : "Attached is the revised agreement; thank you kindly for your review.",
                register: .diplomatic,
                sourceSubject: "改訂版お見積書のご確認依頼",
                sourceSender: "Kenji Sato <k.sato@kuroda-tech.co.jp>",
                savedAtTs: now - 7200,
                isFavorite: true
            ),
            BilingualPhraseEntry(
                id: "demo-vault-3",
                expression: "Subject to mutual sign-off",
                sourceLanguage: "EN",
                nativeTranslation: isZh ? "以双方正式会签确认后为准" : "Conditional upon formal approval from both sides",
                nuanceExplanation: isZh
                    ? "精准表达“方向可谈但尚未构成最终法律或商业承诺”，既体现合作诚意又牢牢守住审批防线。"
                    : "Signals openness to proceed while preserving a strict approval gate before commitment.",
                usageGuidance: isZh
                    ? "在商务条款对齐、排期承诺、预算追加或合作备忘录沟通中用于限定前提条件。"
                    : "Include when sharing tentative timelines, pricing concessions, or scope drafts.",
                avoidWhen: isZh
                    ? "若是内部无需跨方签字的常规交付，使用该词会让人感觉推诿或流程僵化。"
                    : "Avoid in routine internal tasks where no bilateral approval actually exists.",
                reusableTemplate: "We can align on [proposed term/date], subject to mutual sign-off from [teams/stakeholders].",
                exampleSentence: "We are comfortable targeting a May 15 rollout, subject to mutual sign-off on the security addendum.",
                exampleTranslation: isZh
                    ? "在双方就安全补充协议完成会签的前提下，我们可按 5 月 15 日上线推进。"
                    : "We can target May 15 rollout once both sides formally sign off on the security addendum.",
                register: .legalCaution,
                sourceSubject: "Enterprise MSA Redlines — Round 2",
                sourceSender: "Claire Vance <cvance@meridianlegal.com>",
                savedAtTs: now - 14400,
                isFavorite: false
            ),
            BilingualPhraseEntry(
                id: "demo-vault-4",
                expression: "Looping in leadership to unblock sign-off",
                sourceLanguage: "EN",
                nativeTranslation: isZh ? "抄送管理层协助打通审批卡点" : "Bringing in executives to clear an approval bottleneck",
                nuanceExplanation: isZh
                    ? "将“向上告状/施压”包装成中性协作动作（unblock），避免指责具体对接人，体现高管级推进力。"
                    : "Frames escalation constructively around removing a blocker rather than blaming the counterpart.",
                usageGuidance: isZh
                    ? "流程卡滞超过预期周期、需要更高权限特批或跨部门优先级协调时使用。"
                    : "Use when a deal or launch stalls beyond SLA and requires executive sponsorship.",
                avoidWhen: isZh
                    ? "首次沟通或对方尚未有合理时间处理时切勿直接拉管理层，以免破坏信任。"
                    : "Never escalate before giving the primary owner a fair chance to respond.",
                reusableTemplate: "Looping in [Name/Leadership] to help unblock [decision/sign-off] before [milestone].",
                exampleSentence: "Looping in Sarah from Finance to unblock sign-off so procurement can issue the PO today.",
                exampleTranslation: isZh
                    ? "同步抄送财务部的 Sarah 协助打通审批，确保采购部门今日能开出订单。"
                    : "Including Sarah from Finance to clear the approval bottleneck so PO issuance stays on track today.",
                register: .executive,
                sourceSubject: "Re: FY27 Annual Renewal PO Status",
                sourceSender: "Marcus Chen <mchen@acme-corp.com>",
                savedAtTs: now - 21600,
                isFavorite: true
            ),
            BilingualPhraseEntry(
                id: "demo-vault-5",
                expression: "顺祝商祺",
                sourceLanguage: "ZH",
                nativeTranslation: isZh ? "顺祝商业顺遂、合作愉快（正式中文商务落款敬语）" : "Wishing you continued business prosperity (formal Chinese closing)",
                nuanceExplanation: isZh
                    ? "传统而稳重的书面商务结束语，尤其适合正式函件、合作邀约、报价单与大中华区传统企业高管往来。"
                    : "Classic formal Chinese business salutation conveying respect and goodwill in commercial correspondence.",
                usageGuidance: isZh
                    ? "用于首次正式商务拜访、合作提案、合同往来或致敬长辈/重要客户的中文邮件末尾。"
                    : "Use at the close of formal proposals, client correspondence, or executive introductions in Chinese.",
                avoidWhen: isZh
                    ? "日常高频协作邮件或技术故障排查工单中显得偏书面老派，日常可用“祝好”或“感谢配合”。"
                    : "Too stiff for rapid engineering threads or casual day-to-day check-ins; prefer 「祝好」.",
                reusableTemplate: "以上方案请审阅，如有任何问题欢迎随时沟通。顺祝商祺！",
                exampleSentence: "附件为本季度联合推广方案与预算明细，敬请查收。顺祝商祺！",
                exampleTranslation: isZh
                    ? "附上本季度联合推广方案及预算明细供审阅，谨祝商祺。"
                    : "Attached please find this quarter's joint campaign proposal and budget. Best regards for your business.",
                register: .negotiation,
                sourceSubject: "2026 华东区渠道合作意向书",
                sourceSender: "林致远 <zhiyuan.lin@apex-partners.cn>",
                savedAtTs: now - 43200,
                isFavorite: false
            ),
        ]
    }
}
