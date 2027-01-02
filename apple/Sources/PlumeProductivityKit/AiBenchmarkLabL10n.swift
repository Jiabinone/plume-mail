import Foundation

/// Complete English and Simplified Chinese localization tables for
/// AI Provider & Translation Fidelity Live Benchmark Lab.
public enum AiBenchmarkLabL10n: Sendable {
    public static let enTable: [String: String] = [
        // Settings Card
        "card.title": "AI Benchmark & Fidelity Lab",
        "card.footer": "Run non-destructive A/B streaming probes to measure real TTFT, throughput, glossary term locking, and numeric/date fact fidelity without overwriting saved settings.",
        "card.badge.demo_sample": "Demo Probe",
        "card.badge.winner_score": "Winner %1$lld/100",
        "card.badge.ready": "Not Run Yet",
        "card.kpi.winner": "Best Config",
        "card.kpi.ttft": "TTFT",
        "card.kpi.ttft_vs": "vs %1$@",
        "card.kpi.glossary": "Glossary Lock",
        "card.kpi.facts": "Fact Fidelity",
        "card.kpi.overall_sub": "Score %1$lld/100",
        "card.kpi.throughput_sub": "%1$@ ch/s",
        "card.kpi.empty_value": "—",
        "card.kpi.empty_sub": "Run A/B probe",
        "card.action.open_lab": "Open Benchmark Lab",
        "card.action.quick_run": "Quick Run A/B",
        "card.action.running": "Probing…",

        // Sheet Chrome
        "sheet.title": "AI Provider & Translation Fidelity Lab",
        "sheet.subtitle": "Compare protocol, model, and reasoning effort side-by-side on real streaming TTFT and fidelity",
        "sheet.done": "Done",
        "sheet.demo_banner": "Demo mode active: probes use deterministic simulated streaming metrics differentiating Responses API vs Chat Completions and reasoning effort. Configure an endpoint & key in Settings -> AI for live measurement.",

        // Suite Selector
        "suite.section_title": "Benchmark Email Suite",
        "suite.saas_contract_en_zh.title": "SaaS Enterprise Contract",
        "suite.saas_contract_en_zh.subtitle": "EN → ZH · MSA renewal, SLA & Net-30 glossary",
        "suite.exec_schedule_ja_en.title": "Tokyo Executive Schedule",
        "suite.exec_schedule_ja_en.subtitle": "JA → EN · Timestamps, Yen budget & Ringi term",
        "suite.euro_invoice_de_zh.title": "European VAT Invoice",
        "suite.euro_invoice_de_zh.subtitle": "DE → ZH · IBAN, Euro totals & MwSt locking",
        "suite.custom.title": "Custom Snippet",
        "suite.custom.subtitle": "Bring your own email, glossary & fact checks",
        "suite.custom.target_lang": "Target Language",
        "suite.custom.subject": "Sample Subject",
        "suite.custom.body": "Sample Body",
        "suite.custom.glossary": "Glossary Rules (one per line: term or source = target)",
        "suite.custom.facts": "Expected Facts (comma-separated: amounts, dates, IDs)",
        "suite.fixture.glossary_count": "%1$lld glossary rules",
        "suite.fixture.facts_count": "%1$lld facts checked",

        // Arm Config
        "arm.a.title": "Preset A",
        "arm.b.title": "Preset B",
        "arm.field.protocol": "Protocol",
        "arm.field.model": "Model",
        "arm.field.model_placeholder": "e.g. gpt-4.1-mini",
        "arm.field.reasoning": "Reasoning",
        "arm.field.tone": "Tone",
        "arm.tone.formal": "Formal",
        "arm.tone.natural": "Natural",
        "arm.tone.technical": "Technical",
        "arm.tone.literal": "Literal",
        "arm.action.run_ab": "Run A/B Benchmark",
        "arm.action.running_a": "Probing Preset A…",
        "arm.action.running_b": "Probing Preset B…",
        "arm.action.swap": "Swap A/B",

        // Results & Comparison
        "result.winner.arm_a": "Preset A Wins",
        "result.winner.arm_b": "Preset B Wins",
        "result.winner.tie": "Tie — Equivalent Score",
        "result.badge.winner": "WINNER",
        "result.badge.demo": "Simulated",
        "result.badge.live": "Live Stream",
        "result.metric.overall": "Overall Score",
        "result.metric.ttft": "TTFT",
        "result.metric.total": "Total Latency",
        "result.metric.throughput": "Throughput",
        "result.metric.glossary": "Glossary Lock",
        "result.metric.facts": "Fact Preservation",
        "result.output.subject_label": "Translated Subject",
        "result.output.body_label": "Translated Body",
        "result.pills.matched": "Locked",
        "result.pills.missed": "Missed",
        "result.pills.facts_ok": "All %1$lld facts preserved",
        "result.pills.facts_missing": "Missing facts: %1$@",
        "result.empty.title": "Ready to Benchmark",
        "result.empty.subtitle": "Choose an email suite and configure Preset A vs Preset B, then click Run A/B Benchmark to measure live streaming TTFT and translation fidelity.",
        "result.error.prefix": "Probe failed: %1$@",

        // Rationale
        "rationale.only_a_ok": "Preset A succeeded (%1$lld/100) while Preset B returned an error.",
        "rationale.only_b_ok": "Preset B succeeded (%1$lld/100) while Preset A returned an error.",
        "rationale.both_failed": "Both probes failed. Check your AI endpoint URL, API key, and model ID.",
        "rationale.advantage": "%1$@ leads by +%2$lld pts (%3$@ TTFT, %4$lld%% glossary, %5$lld%% facts).",
        "rationale.tie_detail": "Both presets scored %1$lld/100 with matching fidelity and latency.",

        // Footer & Actions
        "footer.apply_winner": "Apply Winner to AI Settings",
        "footer.applied_notice": "Applied %1$@ (%2$@ · %3$@) to AI Settings draft. Click Save in Settings to persist.",
        "footer.copy_report": "Copy Markdown Report",
        "footer.copied_notice": "Copied Markdown benchmark report to clipboard.",
        "footer.status.ready": "Non-destructive probes · Saved settings stay untouched until you apply & save",
        "footer.status.probing": "Streaming live probes through Rust daemon…",

        // Protocol labels
        "protocol.responses": "Responses API",
        "protocol.chat_completions": "Chat Completions",
        "protocol.auto": "Auto",
        "protocol.cli": "Local CLI",

        // Markdown report headings
        "report.heading": "Plume Mail AI Benchmark & Translation Fidelity Report",
        "report.suite": "Suite",
        "report.winner": "Winner",
        "report.metric": "Metric",
        "report.arm_a": "Preset A",
        "report.arm_b": "Preset B",
    ]

    public static let zhHansTable: [String: String] = [
        // Settings Card
        "card.title": "AI 端点与翻译保真基准实验台",
        "card.footer": "无损执行 A/B 流式探针，实测首字延迟（TTFT）、吞吐速度、术语锁定率与数字/日期事实保真度，不会覆盖已保存设置。",
        "card.badge.demo_sample": "演示探针",
        "card.badge.winner_score": "优胜 %1$lld/100",
        "card.badge.ready": "尚未测试",
        "card.kpi.winner": "最佳配置",
        "card.kpi.ttft": "首字 TTFT",
        "card.kpi.ttft_vs": "对比 %1$@",
        "card.kpi.glossary": "术语锁定",
        "card.kpi.facts": "事实保真",
        "card.kpi.overall_sub": "综合 %1$lld/100",
        "card.kpi.throughput_sub": "%1$@ 字/秒",
        "card.kpi.empty_value": "—",
        "card.kpi.empty_sub": "运行 A/B 实测",
        "card.action.open_lab": "打开基准实验台",
        "card.action.quick_run": "快速运行 A/B",
        "card.action.running": "探针运行中…",

        // Sheet Chrome
        "sheet.title": "AI 端点与翻译保真基准实验台",
        "sheet.subtitle": "并排对比不同协议、模型与推理强度下的流式 TTFT、吞吐率与术语/事实保真度",
        "sheet.done": "完成",
        "sheet.demo_banner": "当前为演示模式：探针将返回确定性流式模拟指标，区分 Responses API 与 Chat Completions 及推理强度差异。在「设置 → AI」配置端点与密钥即可启用真实测量。",

        // Suite Selector
        "suite.section_title": "基准邮件测试集",
        "suite.saas_contract_en_zh.title": "SaaS 企业续约合同",
        "suite.saas_contract_en_zh.subtitle": "英 → 中 · MSA 续约、SLA 与 Net-30 术语锁",
        "suite.exec_schedule_ja_en.title": "东京高管行程简报",
        "suite.exec_schedule_ja_en.subtitle": "日 → 英 · 时间节点、日元预算与稟議术语",
        "suite.euro_invoice_de_zh.title": "欧洲增值税发票对账",
        "suite.euro_invoice_de_zh.subtitle": "德 → 中 · IBAN、欧元金额与 MwSt 锁定",
        "suite.custom.title": "自定义测试片段",
        "suite.custom.subtitle": "自由输入邮件正文、术语表与关键事实",
        "suite.custom.target_lang": "目标语言",
        "suite.custom.subject": "测试主题",
        "suite.custom.body": "测试正文",
        "suite.custom.glossary": "术语规则（每行一条：原词保持 或 原词 = 目标译法）",
        "suite.custom.facts": "关键事实校验（逗号分隔：金额、日期、编号）",
        "suite.fixture.glossary_count": "%1$lld 条术语锁",
        "suite.fixture.facts_count": "%1$lld 项事实校验",

        // Arm Config
        "arm.a.title": "方案 A",
        "arm.b.title": "方案 B",
        "arm.field.protocol": "接口协议",
        "arm.field.model": "模型",
        "arm.field.model_placeholder": "例如 gpt-4.1-mini",
        "arm.field.reasoning": "推理强度",
        "arm.field.tone": "译文语气",
        "arm.tone.formal": "正式商务",
        "arm.tone.natural": "自然地道",
        "arm.tone.technical": "技术精准",
        "arm.tone.literal": "忠实直译",
        "arm.action.run_ab": "运行 A/B 基准测试",
        "arm.action.running_a": "正在探测方案 A…",
        "arm.action.running_b": "正在探测方案 B…",
        "arm.action.swap": "互换 A/B",

        // Results & Comparison
        "result.winner.arm_a": "方案 A 胜出",
        "result.winner.arm_b": "方案 B 胜出",
        "result.winner.tie": "平局 — 综合表现一致",
        "result.badge.winner": "胜出",
        "result.badge.demo": "演示模拟",
        "result.badge.live": "实时流测",
        "result.metric.overall": "综合得分",
        "result.metric.ttft": "首字 TTFT",
        "result.metric.total": "总耗时",
        "result.metric.throughput": "吞吐速度",
        "result.metric.glossary": "术语锁定率",
        "result.metric.facts": "事实保真率",
        "result.output.subject_label": "译文主题",
        "result.output.body_label": "译文正文",
        "result.pills.matched": "已锁定",
        "result.pills.missed": "漏译",
        "result.pills.facts_ok": "全部 %1$lld 项事实准确保留",
        "result.pills.facts_missing": "缺失事实：%1$@",
        "result.empty.title": "准备就绪",
        "result.empty.subtitle": "选择内置跨语言邮件测试集并配置方案 A 与方案 B，点击「运行 A/B 基准测试」即可实测流式 TTFT 与翻译保真度。",
        "result.error.prefix": "探针失败：%1$@",

        // Rationale
        "rationale.only_a_ok": "方案 A 执行成功（%1$lld/100），方案 B 返回错误。",
        "rationale.only_b_ok": "方案 B 执行成功（%1$lld/100），方案 A 返回错误。",
        "rationale.both_failed": "两侧探针均失败，请检查 AI 端点地址、API Key 与模型名称。",
        "rationale.advantage": "%1$@ 领先 +%2$lld 分（TTFT %3$@，术语 %4$lld%%，事实 %5$lld%%）。",
        "rationale.tie_detail": "两套方案均获 %1$lld/100，保真度与延迟表现持平。",

        // Footer & Actions
        "footer.apply_winner": "将胜出方案应用到 AI 设置",
        "footer.applied_notice": "已将 %1$@（%2$@ · %3$@）写入 AI 设置草稿，请在设置底部点击保存生效。",
        "footer.copy_report": "复制 Markdown 报告",
        "footer.copied_notice": "已将 Markdown 基准报告复制到剪贴板。",
        "footer.status.ready": "无损实时探测 · 点击应用并保存前不会改动现有 AI 配置",
        "footer.status.probing": "正在通过 Rust 守护进程执行流式探针…",

        // Protocol labels
        "protocol.responses": "Responses API",
        "protocol.chat_completions": "Chat Completions",
        "protocol.auto": "自动适配",
        "protocol.cli": "本地 CLI",

        // Markdown report headings
        "report.heading": "Plume Mail AI 端点与翻译保真基准报告",
        "report.suite": "测试集",
        "report.winner": "胜出方案",
        "report.metric": "指标",
        "report.arm_a": "方案 A",
        "report.arm_b": "方案 B",
    ]

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        let table = isZh ? zhHansTable : enTable
        return table[key] ?? enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }
}
