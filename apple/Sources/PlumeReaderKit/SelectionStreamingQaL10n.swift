import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization table for the
/// Reader Selection Streaming Contextual Q&A, Instant Glossary-Lock & Register Compare Studio.
public enum SelectionStreamingQaL10n: Sendable {
    public static let enTable: [String: String] = [
        "qa_studio.footer.lock_term": "Lock Term",
        "qa_studio.footer.ask_followup": "Ask AI",

        "qa_studio.glossary.title": "Instant Glossary Lock",
        "qa_studio.glossary.subtitle": "Enforce exact wording across future translations & AI Q&A.",
        "qa_studio.glossary.source_label": "Source",
        "qa_studio.glossary.source_placeholder": "Term or phrase (e.g. Indemnity Cap)",
        "qa_studio.glossary.preserve_toggle": "Preserve Original",
        "qa_studio.glossary.target_label": "Translation",
        "qa_studio.glossary.target_placeholder": "Locked translation…",
        "qa_studio.glossary.target_preserved_hint": "Kept verbatim as source term",
        "qa_studio.glossary.domain_label": "Domain",
        "qa_studio.glossary.domain.general": "General",
        "qa_studio.glossary.domain.engineering": "Engineering",
        "qa_studio.glossary.domain.business": "Business",
        "qa_studio.glossary.domain.legal": "Legal",
        "qa_studio.glossary.domain.product": "Product",
        "qa_studio.glossary.note_label": "Note",
        "qa_studio.glossary.note_placeholder": "Optional context or usage note…",
        "qa_studio.glossary.save_button": "Save & Lock",
        "qa_studio.glossary.saving": "Locking…",
        "qa_studio.glossary.saved_badge": "Locked in SQLite",
        "qa_studio.glossary.saved_local_only": "Locked locally",
        "qa_studio.glossary.retranslate_email": "Re-translate Email",
        "qa_studio.glossary.error.empty_source": "Enter a source term before locking.",
        "qa_studio.glossary.toast.locked": "Locked term \"%@\" in glossary",

        "qa_studio.qa.title": "Streaming Contextual Q&A",
        "qa_studio.qa.demo_badge": "Demo",
        "qa_studio.qa.live_badge": "Live",
        "qa_studio.qa.preset.risk_obligations": "Risk & Obligations",
        "qa_studio.qa.preset.risk_obligations.q": "Are there any hidden risks, obligations, or deadlines in this excerpt?",
        "qa_studio.qa.preset.compare_registers": "Compare 2 Registers",
        "qa_studio.qa.preset.compare_registers.q": "Compare Literal vs. Business Idiomatic renderings of this excerpt, and explain the nuance.",
        "qa_studio.qa.preset.how_to_reply": "How to Reply",
        "qa_studio.qa.preset.how_to_reply.q": "Draft a crisp 1-sentence pushback or confirmation angle for this excerpt.",
        "qa_studio.qa.input.placeholder": "Ask about this excerpt (⏎ to stream)…",
        "qa_studio.qa.action.ask": "Ask",
        "qa_studio.qa.action.stop": "Stop",
        "qa_studio.qa.action.copy": "Copy Answer",
        "qa_studio.qa.action.copied": "Copied",
        "qa_studio.qa.action.quote_reply": "Quote & Reply",
        "qa_studio.qa.reasoning.live": "Reasoning…",
        "qa_studio.qa.reasoning.title": "Reasoning Trace",
        "qa_studio.qa.reasoning.chars": "%lld chars",
        "qa_studio.qa.telemetry.ttft": "TTFT %lldms",
        "qa_studio.qa.telemetry.glossary": "%lld glossary",
        "qa_studio.qa.status.canceled": "Stream stopped",
        "qa_studio.qa.error.ai_disabled": "Enable AI Assistant in Settings to ask live follow-up questions.",
        "qa_studio.qa.history.title": "Earlier Follow-Ups (%lld)",
        "qa_studio.qa.empty_hint": "Pick a quick chip above or ask your own question for a live contextual answer.",
    ]

    public static let zhHansTable: [String: String] = [
        "qa_studio.footer.lock_term": "锁定术语",
        "qa_studio.footer.ask_followup": "追问此段",

        "qa_studio.glossary.title": "一键锁定术语词库",
        "qa_studio.glossary.subtitle": "入库后将在全信翻译与 AI 追问中自动强制生效。",
        "qa_studio.glossary.source_label": "原词",
        "qa_studio.glossary.source_placeholder": "需锁定的术语（如 Indemnity Cap）",
        "qa_studio.glossary.preserve_toggle": "保留原文",
        "qa_studio.glossary.target_label": "译文",
        "qa_studio.glossary.target_placeholder": "输入强制译文…",
        "qa_studio.glossary.target_preserved_hint": "严格保留原词，不作意译",
        "qa_studio.glossary.domain_label": "领域",
        "qa_studio.glossary.domain.general": "通用",
        "qa_studio.glossary.domain.engineering": "工程",
        "qa_studio.glossary.domain.business": "商务",
        "qa_studio.glossary.domain.legal": "法务",
        "qa_studio.glossary.domain.product": "产品",
        "qa_studio.glossary.note_label": "备注",
        "qa_studio.glossary.note_placeholder": "可选：语境或用法说明…",
        "qa_studio.glossary.save_button": "锁定入库",
        "qa_studio.glossary.saving": "正在入库…",
        "qa_studio.glossary.saved_badge": "已同步入库",
        "qa_studio.glossary.saved_local_only": "已锁定到本地",
        "qa_studio.glossary.retranslate_email": "用新术语重译全信",
        "qa_studio.glossary.error.empty_source": "请先输入需要锁定的原词。",
        "qa_studio.glossary.toast.locked": "已将术语「%@」锁定入库",

        "qa_studio.qa.title": "流式语境追问 & 语体对比",
        "qa_studio.qa.demo_badge": "演示",
        "qa_studio.qa.live_badge": "实时",
        "qa_studio.qa.preset.risk_obligations": "风险与隐含义务",
        "qa_studio.qa.preset.risk_obligations.q": "这段表述中是否存在隐含风险、履约义务或关键截止时间？",
        "qa_studio.qa.preset.compare_registers": "双语体对比",
        "qa_studio.qa.preset.compare_registers.q": "请对比这段话的「直译」与「地道商务表达」，并说明语气与措辞差异。",
        "qa_studio.qa.preset.how_to_reply": "如何得体回复",
        "qa_studio.qa.preset.how_to_reply.q": "针对这段内容，给我一个简短得体的确认或婉拒/协商回复角度（1 句话）。",
        "qa_studio.qa.input.placeholder": "围绕选中片段自由追问（按回车开始流式解答）…",
        "qa_studio.qa.action.ask": "追问",
        "qa_studio.qa.action.stop": "停止",
        "qa_studio.qa.action.copy": "复制解答",
        "qa_studio.qa.action.copied": "已复制",
        "qa_studio.qa.action.quote_reply": "引用并回复",
        "qa_studio.qa.reasoning.live": "正在推理…",
        "qa_studio.qa.reasoning.title": "推理过程",
        "qa_studio.qa.reasoning.chars": "%lld 字",
        "qa_studio.qa.telemetry.ttft": "首字 %lldms",
        "qa_studio.qa.telemetry.glossary": "注入 %lld 条术语",
        "qa_studio.qa.status.canceled": "已停止生成",
        "qa_studio.qa.error.ai_disabled": "请在设置中启用 AI 助手以进行实时流式追问。",
        "qa_studio.qa.history.title": "历史追问记录 (%lld)",
        "qa_studio.qa.empty_hint": "点击上方快捷芯片或输入问题，结合整封邮件上下文实时流式解答。",
    ]

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        if isZh, let zh = zhHansTable[key] {
            return zh
        }
        return enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        let locale = Locale(identifier: isZh ? "zh_Hans" : "en")
        let pattern = string(key, localeCode: localeCode)
        return String(format: pattern, locale: locale, arguments: args)
    }
}
