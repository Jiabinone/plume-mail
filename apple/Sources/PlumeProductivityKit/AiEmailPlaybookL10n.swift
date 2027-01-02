import Foundation

/// Self-contained English and Simplified Chinese localization table for the
/// AI Multi-Step Bilingual Email Playbooks & Live Streaming Prompt Chain Studio.
public enum AiEmailPlaybookL10n: Sendable {
    public static let enTable: [String: String] = [
        // Toolbar & Settings Entry
        "button.help": "AI Multi-Step Bilingual Playbooks",
        "button.accessibility": "Open AI Multi-Step Bilingual Email Playbooks Studio",
        "settings.entry.button": "Multi-Step Playbooks",
        "settings.entry.badge": "%1$lld pinned",

        // Language Modes
        "lang_mode.follow_ui": "Follow App Language",
        "lang_mode.match_sender": "Match Sender Language",
        "lang_mode.bilingual": "Bilingual Side-by-Side",
        "lang_mode.english": "English",
        "lang_mode.chinese": "Simplified Chinese",
        "lang_mode.japanese": "Japanese",

        // Variables
        "var.subject": "Subject",
        "var.sender": "Sender",
        "var.body": "Email Body",
        "var.thread_context": "Thread Digest",
        "var.prev_output": "Previous Step",
        "var.step_1_output": "Step 1 Output",
        "var.step_2_output": "Step 2 Output",
        "var.step_3_output": "Step 3 Output",
        "var.ui_language": "App Language",
        "var.sender_language": "Sender Language",

        // Built-in Playbook 1: Bilingual Deep Decode -> Risk Check -> Native Reply
        "pb.bilingual_reply.name": "Foreign Email Decode → Risk Check → Native Reply",
        "pb.bilingual_reply.summary": "Extract locked-term bilingual facts, audit subtext & commercial risks, then draft a native reply in the sender's language.",
        "pb.bilingual_reply.s1.title": "Bilingual Fact & Number Extraction",
        "pb.bilingual_reply.s1.prompt": "Analyze the email below from {{sender}} (Subject: \"{{subject}}\").\nProduce a crisp bilingual side-by-side summary ({{ui_language}} + {{sender_language}}) covering:\n1. Core request & decision needed\n2. Exact amounts, deadlines, SLAs, and named entities\n3. Open questions not yet confirmed.\n\nThread context:\n{{thread_context}}\n\nEmail body:\n{{body}}",
        "pb.bilingual_reply.s2.title": "Subtext & Commercial Risk Audit",
        "pb.bilingual_reply.s2.prompt": "Using the verified bilingual extraction from Step 1 below, audit hidden expectations, commercial/legal liabilities, deadline traps, and negotiation leverage in {{ui_language}}.\nRecommend 3 concrete talking points we should lock down before committing.\n\nStep 1 output:\n{{prev_output}}",
        "pb.bilingual_reply.s3.title": "Native Reply Draft + Back-Translation",
        "pb.bilingual_reply.s3.prompt": "Draft a polished, diplomatic reply to {{sender}} regarding \"{{subject}}\" in {{sender_language}}, incorporating the safeguards and talking points from Step 2.\nDo not include a Subject line. After the ready-to-send reply, add a short `---` divider followed by a concise {{ui_language}} back-translation so I can double-check tone before sending.\n\nStep 1 facts:\n{{step_1_output}}\n\nStep 2 risk guidance:\n{{prev_output}}",

        // Built-in Playbook 2: Vendor Quote / Contract -> Comparison Table -> Counter-Proposal
        "pb.quote_negotiate.name": "Vendor Quote / Contract → Audit Table → Counter-Proposal",
        "pb.quote_negotiate.summary": "Parse pricing & terms into a structured table, flag missing clauses or renewal traps, and draft a diplomatic counter-offer.",
        "pb.quote_negotiate.s1.title": "Structured Pricing & Terms Table",
        "pb.quote_negotiate.s1.prompt": "Extract every commercial line item, unit price, total fee, lead time, payment milestone, SLA, and renewal clause from {{sender}}'s email (\"{{subject}}\") into a clean Markdown table in {{ui_language}}. Mark any unspecified terms as `TBD`.\n\nEmail body:\n{{body}}",
        "pb.quote_negotiate.s2.title": "Commercial Risk & Gap Audit",
        "pb.quote_negotiate.s2.prompt": "Review the extracted commercial table from Step 1 in {{ui_language}}. Highlight:\n- Auto-renewal or hidden fee traps\n- Unfavorable liability, SLA credit caps, or payment schedules\n- Specific target concessions we should request (with realistic fallback positions).\n\nStep 1 table:\n{{prev_output}}",
        "pb.quote_negotiate.s3.title": "Polite Cross-Language Counter-Proposal",
        "pb.quote_negotiate.s3.prompt": "Write a firm yet collaborative negotiation reply to {{sender}} in {{sender_language}} based on Step 2's target concessions.\nThank them for the proposal, confirm items we accept, and clearly list our requested commercial adjustments with proposed next steps. Output only the email body.\n\nExtracted terms:\n{{step_1_output}}\n\nNegotiation strategy:\n{{prev_output}}",

        // Built-in Playbook 3: Incident / Escalation -> Root Cause Timeline -> Dual Comms
        "pb.incident_comms.name": "Incident Escalation → Root-Cause Timeline → Dual Comms",
        "pb.incident_comms.summary": "Reconstruct a bilingual incident timeline, write an internal postmortem brief, and craft a safe external customer update.",
        "pb.incident_comms.s1.title": "Bilingual Timeline & Ownership Gaps",
        "pb.incident_comms.s1.prompt": "Reconstruct the chronological incident timeline, affected scope, confirmed facts vs. unverified claims, and ownership gaps from {{sender}}'s escalation (\"{{subject}}\") in bilingual side-by-side format ({{ui_language}} + {{sender_language}}).\n\nThread context:\n{{thread_context}}\n\nEmail body:\n{{body}}",
        "pb.incident_comms.s2.title": "Internal Engineering & Ops Brief",
        "pb.incident_comms.s2.prompt": "Based on Step 1's timeline, write a concise internal executive & engineering brief in {{ui_language}}: severity assessment, immediate mitigation owners, SLA exposure, and 24-hour verification checkpoints.\n\nTimeline:\n{{prev_output}}",
        "pb.incident_comms.s3.title": "External Customer-Safe Update",
        "pb.incident_comms.s3.prompt": "Draft a calm, transparent, customer-safe status update to {{sender}} in {{sender_language}} that acknowledges impact, shares confirmed mitigation progress without exposing internal blame or speculative root causes, and states the next update window. Output the ready-to-send email body.\n\nTimeline:\n{{step_1_output}}\n\nInternal brief:\n{{prev_output}}",

        // Built-in Playbook 4: Long Report -> 3-Line Exec Summary -> Action Plan & Delegation
        "pb.exec_delegate.name": "Long Update → 3-Line Exec Summary → Action & Delegation",
        "pb.exec_delegate.summary": "Condense sprawling threads into 3 executive takeaways, extract owners & deadlines, and draft a crisp delegation message.",
        "pb.exec_delegate.s1.title": "3-Line Executive Summary",
        "pb.exec_delegate.s1.prompt": "Distill the email below from {{sender}} (\"{{subject}}\") into exactly 3 high-signal executive lines in {{ui_language}}: (1) Headline outcome, (2) Key metric or risk, (3) Decision required.\n\nThread context:\n{{thread_context}}\n\nEmail body:\n{{body}}",
        "pb.exec_delegate.s2.title": "Action Items, Owners & Deadlines",
        "pb.exec_delegate.s2.prompt": "Using the executive summary and original email, produce a prioritized Markdown checklist in {{ui_language}} with columns/fields for Task, Suggested Owner, Target Due Date, and Dependency/Blocker.\n\nExecutive summary:\n{{prev_output}}\n\nSource excerpt:\n{{body}}",
        "pb.exec_delegate.s3.title": "One-Click Delegation Draft",
        "pb.exec_delegate.s3.prompt": "Turn the action checklist from Step 2 into a crisp, empowering delegation email body in {{ui_language}} ready to send to the team. Group tasks clearly by owner and end with a short alignment check-in ask.\n\nExecutive summary:\n{{step_1_output}}\n\nAction checklist:\n{{prev_output}}",

        // Demo Custom Playbook
        "pb.demo_partner_brief.name": "Cross-Border Partner Sync Brief",
        "pb.demo_partner_brief.summary": "Custom 2-step chain for rapid bilingual partner notes and follow-up confirmation.",
        "pb.demo_partner_brief.s1.title": "Bilingual Alignment Snapshot",
        "pb.demo_partner_brief.s1.prompt": "Summarize {{sender}}'s message (\"{{subject}}\") in bilingual side-by-side bullets ({{ui_language}} + {{sender_language}}) focusing on partnership milestones and open approvals.\n\n{{body}}",
        "pb.demo_partner_brief.s2.title": "Friendly Confirmation Note",
        "pb.demo_partner_brief.s2.prompt": "Draft a concise, warm confirmation reply in {{sender_language}} acknowledging the milestones from Step 1 and proposing a quick sync slot.\n\nStep 1 snapshot:\n{{prev_output}}",

        // Studio Shell & Sidebar
        "studio.title": "AI Bilingual Playbooks Studio",
        "studio.subtitle": "Chain 2–4 live streaming AI steps with editable intermediate states & Responses API reasoning",
        "studio.mode.run": "Run Chain",
        "studio.mode.edit": "Orchestrate",
        "studio.sidebar.pinned": "Pinned Playbooks",
        "studio.sidebar.all": "All Playbooks",
        "studio.sidebar.new": "New Playbook",
        "studio.sidebar.import": "Import",
        "studio.sidebar.export": "Export",
        "studio.sidebar.reset_builtins": "Restore Built-ins",
        "studio.badge.builtin": "Built-in",
        "studio.badge.custom": "Custom",
        "studio.badge.steps_count": "%1$lld steps",
        "studio.badge.demo": "Demo Stream",

        // Context Strip & Run Controls
        "context.sample_badge": "Sample Cross-Border Email",
        "context.live_badge": "Current Email",
        "context.detected_lang": "Sender: %1$@",
        "context.thread_count": "%1$lld in thread",
        "run.all": "Run All Steps",
        "run.running": "Running Step %1$lld/%2$lld…",
        "run.stop": "Stop Chain",
        "run.clear": "Clear Results",
        "run.ai_disabled_banner": "AI is currently disabled in Settings. Enable an AI provider or launch in --demo mode to stream playbooks.",
        "run.hitl_hint": "Tip: Edit any completed step's output inline, then click \"Continue From Here\" to feed your revised facts into downstream steps.",

        // Step Card
        "step.badge.index": "Step %1$lld",
        "step.badge.glossary": "Glossary",
        "step.badge.glossary_hits": "%1$lld terms",
        "step.badge.reply_target": "Reply Draft",
        "step.badge.edited": "Edited",
        "step.status.idle": "Ready",
        "step.status.queued": "Queued",
        "step.status.running": "Streaming…",
        "step.status.thinking": "Thinking…",
        "step.status.completed": "Done",
        "step.status.canceled": "Stopped",
        "step.status.failed": "Failed",
        "step.action.edit_output": "Edit Output",
        "step.action.preview_output": "Preview",
        "step.action.rerun_step": "Rerun Step",
        "step.action.continue_from_here": "Continue From Here",
        "step.action.copy": "Copy",
        "step.action.copied": "Copied",
        "step.output.empty_idle": "Pending execution — run the playbook to stream this step.",
        "step.output.empty_queued": "Waiting for previous step to finish…",
        "step.output.edit_placeholder": "Refine this step's output before chaining into the next step…",
        "step.reasoning.title": "Reasoning Trace",
        "step.reasoning.live": "Thinking Live…",
        "step.reasoning.chars": "%1$lld chars",
        "step.telemetry.ttft": "TTFT",
        "step.telemetry.time": "Time",
        "step.telemetry.speed": "Speed",

        // Orchestration Editor
        "editor.header": "Playbook Orchestration",
        "editor.builtin_notice": "Built-in playbooks can be duplicated to customize freely, or edited directly (restore built-ins anytime).",
        "editor.field.name": "Playbook Name",
        "editor.field.name_placeholder": "e.g., Enterprise Renewal → Risk Audit → Executive Reply",
        "editor.field.summary": "Short Description",
        "editor.field.summary_placeholder": "What does this multi-step chain accomplish?",
        "editor.field.icon": "Icon",
        "editor.field.pin": "Pin to quick list",
        "editor.steps.section": "Chain Steps (%1$lld/4)",
        "editor.steps.add": "Add Step",
        "editor.step.title_placeholder": "Step title…",
        "editor.step.scenario": "Route",
        "editor.step.language": "Language",
        "editor.step.glossary_toggle": "Inject SQLite Glossary",
        "editor.step.reply_toggle": "Use as Final Reply Draft",
        "editor.step.prompt_label": "Prompt Template",
        "editor.step.variables_label": "Insert Variable:",
        "editor.action.save": "Save Playbook",
        "editor.action.duplicate": "Duplicate",
        "editor.action.delete": "Delete",
        "editor.action.delete_confirm": "Confirm Delete",
        "editor.action.cancel": "Cancel",

        // Footer Handoff & Toasts
        "footer.copy_dossier": "Copy Full Bilingual Dossier (MD)",
        "footer.copied_dossier": "Copied Dossier",
        "footer.send_compose": "Send Final Step to Reply Draft",
        "footer.done": "Done",
        "footer.status.completed": "%1$lld/%2$lld steps completed",
        "footer.status.ready": "Ready to stream %1$lld steps",
        "toast.copied_dossier": "Copied full bilingual Markdown dossier",
        "toast.sent_compose": "Loaded playbook reply draft into Compose",
        "toast.saved": "Playbook saved",
        "toast.duplicated": "Duplicated as custom playbook",
        "toast.deleted": "Custom playbook deleted",
        "toast.restored": "Restored built-in playbooks",
        "toast.exported": "Exported %1$lld playbooks",
        "toast.imported": "Imported %1$lld playbooks",

        // Errors
        "error.empty_name": "Playbook name cannot be empty.",
        "error.empty_steps": "A playbook must contain at least 1 step.",
        "error.too_many_steps": "A playbook can contain at most %1$lld steps.",
        "error.empty_step_title": "Step %1$lld title cannot be empty.",
        "error.empty_step_prompt": "Step %1$lld prompt template cannot be empty.",
        "error.too_many_playbooks": "Playbook library cannot exceed %1$lld playbooks.",
        "error.payload_too_large": "Import file exceeds the 512 KiB safety limit.",
        "error.invalid_json": "Could not decode playbooks JSON file.",
        "error.unsupported_schema": "Unsupported playbooks schema version (%1$lld).",
        "error.no_valid_playbooks": "No valid playbooks found in the selected file.",
    ]

    public static let zhHansTable: [String: String] = [
        // Toolbar & Settings Entry
        "button.help": "AI 多步双语剧本（Playbooks）",
        "button.accessibility": "打开 AI 多步双语邮件编排剧本工作室",
        "settings.entry.button": "多步剧本工坊（Playbooks）",
        "settings.entry.badge": "%1$lld 个置顶",

        // Language Modes
        "lang_mode.follow_ui": "跟随应用语言",
        "lang_mode.match_sender": "匹配发件人语种",
        "lang_mode.bilingual": "双语对照输出",
        "lang_mode.english": "英文 (English)",
        "lang_mode.chinese": "简体中文",
        "lang_mode.japanese": "日文 (日本語)",

        // Variables
        "var.subject": "邮件主题",
        "var.sender": "发件人",
        "var.body": "邮件正文",
        "var.thread_context": "会话脉络",
        "var.prev_output": "上一步输出",
        "var.step_1_output": "第 1 步输出",
        "var.step_2_output": "第 2 步输出",
        "var.step_3_output": "第 3 步输出",
        "var.ui_language": "应用语言",
        "var.sender_language": "发件人语种",

        // Built-in Playbook 1
        "pb.bilingual_reply.name": "外语邮件全链路精解 → 风险洞察 → 目标语速回",
        "pb.bilingual_reply.summary": "先做术语锁定双语核心摘要与数值清单，再审阅隐含诉求与商业风险，最后生成匹配发件人语种的回复草稿与母语回译。",
        "pb.bilingual_reply.s1.title": "双语核心事实与数值提取",
        "pb.bilingual_reply.s1.prompt": "请分析下方来自 {{sender}}（主题：“{{subject}}”）的邮件，按双语对照格式（{{ui_language}} + {{sender_language}}）输出精炼结构化摘要：\n1. 核心诉求与需决策事项\n2. 关键金额、截止日期、SLA 承诺与关键主体\n3. 尚未明确或需进一步确认的缺口。\n\n会话脉络：\n{{thread_context}}\n\n邮件正文：\n{{body}}",
        "pb.bilingual_reply.s2.title": "潜台词与商业风险审计",
        "pb.bilingual_reply.s2.prompt": "基于第 1 步已提取的双语事实，请用{{ui_language}}深度拆解对方的隐含诉求、潜在商业/履约风险、排期陷阱与谈判筹码，并给出 3 条回复前必须锁定的关键沟通口径。\n\n第 1 步输出：\n{{prev_output}}",
        "pb.bilingual_reply.s3.title": "目标语地道速回 + 母语回译",
        "pb.bilingual_reply.s3.prompt": "请结合第 2 步的风险防线与沟通要点，用 {{sender_language}} 就“{{subject}}”给 {{sender}} 起草一封专业得体、可直接发送的回复正文（不要包含 Subject 主题行）。\n在回复正文下方加上 `---` 分隔线，并附一段简洁的{{ui_language}}回译核对语气。\n\n第 1 步事实：\n{{step_1_output}}\n\n第 2 步风控建议：\n{{prev_output}}",

        // Built-in Playbook 2
        "pb.quote_negotiate.name": "供应商报价/合同收件 → 结构化对比表 → 谈判反提案",
        "pb.quote_negotiate.summary": "自动提取价格/周期/条款 Markdown 对比表，审计商业风险与缺失项，再生成礼貌跨语种砍价与澄清回复。",
        "pb.quote_negotiate.s1.title": "价格与条款结构化对比表",
        "pb.quote_negotiate.s1.prompt": "请从 {{sender}} 的邮件（“{{subject}}”）中提取所有报价明细、单价、总价、交付周期、付款节点、SLA 指标与续约条款，用{{ui_language}}整理为清晰的 Markdown 表格；未提及项标注 `待确认`。\n\n邮件正文：\n{{body}}",
        "pb.quote_negotiate.s2.title": "商业风险与缺失项审计",
        "pb.quote_negotiate.s2.prompt": "请用{{ui_language}}审计第 1 步提取的报价/条款表，重点指出：\n- 自动续约、涨价条款或隐性费用陷阱\n- 不利于我方的赔付上限、违约责任或账期安排\n- 建议争取的 3 项具体让步目标及可接受底线。\n\n第 1 步表格：\n{{prev_output}}",
        "pb.quote_negotiate.s3.title": "跨语种礼貌反提案回复",
        "pb.quote_negotiate.s3.prompt": "请依据第 2 步的谈判策略，用 {{sender_language}} 给 {{sender}} 撰写一封坚定但合作友好的谈判反提案邮件正文：先感谢报价并肯定已达成共识的部分，再逐条提出我方期望调整的条款与推进时间点（仅输出邮件正文）。\n\n第 1 步条款：\n{{step_1_output}}\n\n第 2 步策略：\n{{prev_output}}",

        // Built-in Playbook 3
        "pb.incident_comms.name": "事故/客诉升级 → 根因双语脉络 → 内外双受众通报",
        "pb.incident_comms.summary": "先还原故障双语时间线与责任缺口，再输出内部复盘简报，最后生成对外客户安全口径通报。",
        "pb.incident_comms.s1.title": "双语故障时间线与责任缺口",
        "pb.incident_comms.s1.prompt": "请根据 {{sender}} 的升级邮件（“{{subject}}”），以双语对照格式（{{ui_language}} + {{sender_language}}）还原按时间排序的故障脉络、影响范围、已证实事实与待核查疑点，以及当前责任归属缺口。\n\n会话脉络：\n{{thread_context}}\n\n邮件正文：\n{{body}}",
        "pb.incident_comms.s2.title": "内部技术与管理复盘简报",
        "pb.incident_comms.s2.prompt": "基于第 1 步时间线，请用{{ui_language}}输出一份内部复盘与应急简报：严重度分级、止血措施与责任人、SLA 违约风险评估，以及未来 24 小时验证检查点。\n\n第 1 步脉络：\n{{prev_output}}",
        "pb.incident_comms.s3.title": "对外客户安全口径通报",
        "pb.incident_comms.s3.prompt": "请用 {{sender_language}} 给 {{sender}} 起草一封冷静、透明且合规的对外客户通报正文：诚恳回应影响、同步已确认的恢复与止血进展（不暴露内部指责或未经证实的根因猜测），并明确下次同步时间窗口。\n\n第 1 步脉络：\n{{step_1_output}}\n\n第 2 步内部简报：\n{{prev_output}}",

        // Built-in Playbook 4
        "pb.exec_delegate.name": "长文周报/战略邮件 → 高管三行结论 → 待办清单与委派文案",
        "pb.exec_delegate.summary": "先提炼跨语种高管三行结论，再拆解含负责人与截止日的可执行清单，最后生成一键委派邮件草稿。",
        "pb.exec_delegate.s1.title": "高管三行核心结论",
        "pb.exec_delegate.s1.prompt": "请将来自 {{sender}}（“{{subject}}”）的长邮件用{{ui_language}}浓缩为严格 3 行高管级结论：(1) 核心结果/进展，(2) 关键指标或阻塞风险，(3) 需要拍板的事项。\n\n会话脉络：\n{{thread_context}}\n\n邮件正文：\n{{body}}",
        "pb.exec_delegate.s2.title": "可执行待办与负责人清单",
        "pb.exec_delegate.s2.prompt": "结合高管结论与原邮件细节，用{{ui_language}}拆解一份按优先级排序的 Markdown 待办清单，列出：任务项、建议负责人、目标截止时间、依赖或阻塞项。\n\n第 1 步结论：\n{{prev_output}}\n\n原邮件摘录：\n{{body}}",
        "pb.exec_delegate.s3.title": "一键委派协同邮件草稿",
        "pb.exec_delegate.s3.prompt": "请将第 2 步的待办清单整理为一封清晰高效的{{ui_language}}委派邮件正文，按负责人分组列出具体交付与截止时间，并在结尾附上简短的进度同步约定。\n\n第 1 步结论：\n{{step_1_output}}\n\n第 2 步清单：\n{{prev_output}}",

        // Demo Custom Playbook
        "pb.demo_partner_brief.name": "跨境合作伙伴速报与确认链",
        "pb.demo_partner_brief.summary": "自定义 2 步工作流：快速提取双语合作里程碑并生成友好确认回复。",
        "pb.demo_partner_brief.s1.title": "双语合作里程碑速览",
        "pb.demo_partner_brief.s1.prompt": "请用双语对照要点（{{ui_language}} + {{sender_language}}）提炼 {{sender}} 邮件（“{{subject}}”）中的合作里程碑与待审批事项。\n\n{{body}}",
        "pb.demo_partner_brief.s2.title": "友好确认与约会回复",
        "pb.demo_partner_brief.s2.prompt": "请用 {{sender_language}} 基于第 1 步里程碑起草一封简洁友好的确认回复，并提议下周快速对齐时段。\n\n第 1 步速览：\n{{prev_output}}",

        // Studio Shell & Sidebar
        "studio.title": "AI 多步双语剧本工作室",
        "studio.subtitle": "串联 2–4 步实时流式提示词链，支持 Responses API 思考轨迹与人类在环中间态修订",
        "studio.mode.run": "流式执行",
        "studio.mode.edit": "编排剧本",
        "studio.sidebar.pinned": "置顶剧本",
        "studio.sidebar.all": "全部剧本",
        "studio.sidebar.new": "新建剧本",
        "studio.sidebar.import": "导入",
        "studio.sidebar.export": "导出",
        "studio.sidebar.reset_builtins": "恢复内置剧本",
        "studio.badge.builtin": "内置",
        "studio.badge.custom": "自定义",
        "studio.badge.steps_count": "%1$lld 步",
        "studio.badge.demo": "演示流",

        // Context Strip & Run Controls
        "context.sample_badge": "跨语种演示邮件",
        "context.live_badge": "当前邮件上下文",
        "context.detected_lang": "发件语种：%1$@",
        "context.thread_count": "会话共 %1$lld 封",
        "run.all": "一键连跑全部步骤",
        "run.running": "正在执行第 %1$lld/%2$lld 步…",
        "run.stop": "停止链式执行",
        "run.clear": "清空结果",
        "run.ai_disabled_banner": "当前尚未在设置中开启 AI 功能。请先启用 AI 服务或使用 --demo 模式体验流式连跑。",
        "run.hitl_hint": "人类在环提示：任意步骤完成后均可直接编辑修正结论，再点「从此步续跑后续」，下一步将自动注入修订后的 {{prev_output}}。",

        // Step Card
        "step.badge.index": "第 %1$lld 步",
        "step.badge.glossary": "术语锁定",
        "step.badge.glossary_hits": "命中 %1$lld 条",
        "step.badge.reply_target": "回复草稿步",
        "step.badge.edited": "已手动修订",
        "step.status.idle": "待执行",
        "step.status.queued": "排队中",
        "step.status.running": "流式生成中…",
        "step.status.thinking": "深度思考中…",
        "step.status.completed": "已完成",
        "step.status.canceled": "已中止",
        "step.status.failed": "执行失败",
        "step.action.edit_output": "编辑输出",
        "step.action.preview_output": "完成编辑",
        "step.action.rerun_step": "仅重跑此步",
        "step.action.continue_from_here": "从此步续跑后续",
        "step.action.copy": "复制此步",
        "step.action.copied": "已复制",
        "step.output.empty_idle": "尚未执行 — 点击上方「一键连跑全部步骤」开始流式推演。",
        "step.output.empty_queued": "等待前置步骤完成后自动注入并启动…",
        "step.output.edit_placeholder": "在此直接修订本步结论，后续步骤将自动读取修订后的内容…",
        "step.reasoning.title": "思考过程",
        "step.reasoning.live": "实时思考中…",
        "step.reasoning.chars": "%1$lld 字",
        "step.telemetry.ttft": "首字",
        "step.telemetry.time": "耗时",
        "step.telemetry.speed": "速率",

        // Orchestration Editor
        "editor.header": "剧本步骤编排",
        "editor.builtin_notice": "内置剧本可直接编辑或一键复制改造；随时可点击左侧「恢复内置剧本」还原默认。",
        "editor.field.name": "剧本名称",
        "editor.field.name_placeholder": "例如：海外报价拆解 → 商业风险审计 → 谈判反提案",
        "editor.field.summary": "剧本简介",
        "editor.field.summary_placeholder": "简述这套多步工作流解决什么邮件场景",
        "editor.field.icon": "图标",
        "editor.field.pin": "置顶到常用列表",
        "editor.steps.section": "串联步骤（%1$lld/4）",
        "editor.steps.add": "新增步骤",
        "editor.step.title_placeholder": "步骤名称…",
        "editor.step.scenario": "场景路由",
        "editor.step.language": "输出语种",
        "editor.step.glossary_toggle": "自动注入 SQLite 专业术语库",
        "editor.step.reply_toggle": "作为最终回复草稿步",
        "editor.step.prompt_label": "提示词模板",
        "editor.step.variables_label": "点击插入变量：",
        "editor.action.save": "保存剧本",
        "editor.action.duplicate": "复制改造",
        "editor.action.delete": "删除",
        "editor.action.delete_confirm": "确认删除",
        "editor.action.cancel": "取消",

        // Footer Handoff & Toasts
        "footer.copy_dossier": "复制完整双语卷宗 (MD)",
        "footer.copied_dossier": "已复制卷宗",
        "footer.send_compose": "发送最终结果到回复草稿",
        "footer.done": "完成",
        "footer.status.completed": "已完成 %1$lld/%2$lld 步",
        "footer.status.ready": "就绪 · 共 %1$lld 个串联步骤",
        "toast.copied_dossier": "已复制完整多步双语卷宗（Markdown）",
        "toast.sent_compose": "已将剧本最终回复草稿载入写信窗口",
        "toast.saved": "剧本已保存",
        "toast.duplicated": "已复制为自定义剧本",
        "toast.deleted": "已删除自定义剧本",
        "toast.restored": "已恢复内置剧本",
        "toast.exported": "已导出 %1$lld 套剧本",
        "toast.imported": "已导入 %1$lld 套剧本",

        // Errors
        "error.empty_name": "剧本名称不能为空。",
        "error.empty_steps": "每个剧本至少需要包含 1 个步骤。",
        "error.too_many_steps": "每个剧本最多支持 %1$lld 个步骤。",
        "error.empty_step_title": "第 %1$lld 步的标题不能为空。",
        "error.empty_step_prompt": "第 %1$lld 步的提示词模板不能为空。",
        "error.too_many_playbooks": "剧本库最多支持保存 %1$lld 套剧本。",
        "error.payload_too_large": "导入文件超过 512 KiB 安全上限。",
        "error.invalid_json": "无法解析剧本 JSON 文件。",
        "error.unsupported_schema": "不支持的剧本导出版本（%1$lld）。",
        "error.no_valid_playbooks": "所选文件中未找到有效的剧本定义。",
    ]

    public static func resolvedLocaleCode(from localeCode: String) -> String {
        let normalized = localeCode
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "_", with: "-")
            .lowercased()
        if normalized == "zh"
            || normalized.hasPrefix("zh-hans")
            || normalized.hasPrefix("zh-cn")
            || normalized.hasPrefix("zh-sg")
        {
            return "zh-Hans"
        }
        return "en"
    }

    public static func string(_ key: String, localeCode: String) -> String {
        let resolved = resolvedLocaleCode(from: localeCode)
        let table = resolved == "zh-Hans" ? zhHansTable : enTable
        return table[key] ?? enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ arguments: CVarArg...) -> String {
        let resolved = resolvedLocaleCode(from: localeCode)
        let template = string(key, localeCode: resolved)
        return String(format: template, locale: Locale(identifier: resolved), arguments: arguments)
    }
}
