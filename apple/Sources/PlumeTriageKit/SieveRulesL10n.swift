import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization dictionary for
/// the RFC 5228 Sieve Server-Side Filter Compiler & Importer Studio.
public enum SieveRulesL10n: Sendable {
    public static let enTable: [String: String] = [
        // Settings Header & Studio Sheet Chrome
        "sieve.settings.button": "Sieve",
        "sieve.settings.button_help": "Open RFC 5228 Sieve Filter Studio",
        "sieve.studio.title": "RFC 5228 Sieve Studio",
        "sieve.studio.subtitle": "Compile Plume rules to server-side Sieve scripts or import Fastmail & Dovecot filters.",
        "sieve.studio.tab.export": "Export to Sieve",
        "sieve.studio.tab.import": "Import from Sieve",
        "sieve.studio.done": "Done",

        // Export Tab
        "sieve.export.rules_header": "Rules to Compile (%lld/%lld)",
        "sieve.export.select_all": "All",
        "sieve.export.select_none": "None",
        "sieve.export.empty_rules_title": "No Mail Rules Yet",
        "sieve.export.empty_rules_desc": "Create a rule first or switch to Import from Sieve to load a server script.",
        "sieve.export.capabilities_header": "Required Sieve Capabilities",
        "sieve.export.no_capabilities": "No extensions required",
        "sieve.export.warnings_header": "Conversion Notes (%lld)",
        "sieve.export.script_header": "Generated Sieve Script",
        "sieve.export.summary": "%lld exported · %lld skipped · %lld notes",
        "sieve.export.copy": "Copy Script",
        "sieve.export.copied": "Copied",
        "sieve.export.save": "Save .sieve…",
        "sieve.export.save_panel_title": "Save RFC 5228 Sieve Script",
        "sieve.export.default_filename": "plume-mail-rules.sieve",
        "sieve.export.save_success": "Saved Sieve script to %@.",
        "sieve.export.save_failed": "Failed to save Sieve script: %@",
        "sieve.export.disabled_badge": "Disabled",

        // Import Tab
        "sieve.import.open_file": "Open .sieve File…",
        "sieve.import.load_sample": "Load Sample",
        "sieve.import.clear": "Clear",
        "sieve.import.open_panel_title": "Open Sieve Filter Script",
        "sieve.import.read_failed": "Failed to read Sieve file: %@",
        "sieve.import.input_header": "Sieve Script Input",
        "sieve.import.input_placeholder": "Paste an RFC 5228 Sieve script or load a Fastmail / Dovecot sample…",
        "sieve.import.preview_header": "Parsed Rules Preview",
        "sieve.import.empty_preview_title": "No Sieve Rules Detected",
        "sieve.import.empty_preview_desc": "Paste a Sieve script or click Load Sample to inspect parsed rules and diagnostics.",
        "sieve.import.stat.exact": "%lld Exact",
        "sieve.import.stat.partial": "%lld Partial",
        "sieve.import.stat.duplicate": "%lld Duplicate",
        "sieve.import.stat.skipped": "%lld Skipped",
        "sieve.import.fidelity.exact": "Exact",
        "sieve.import.fidelity.partial": "Partial",
        "sieve.import.fidelity.duplicate": "Duplicate",
        "sieve.import.fidelity.skipped": "Skipped",
        "sieve.import.confirm": "Import Selected (%lld)",
        "sieve.import.importing": "Importing…",
        "sieve.import.success": "Imported %lld rules from Sieve script.",
        "sieve.import.partial_save": "Imported %1$lld rules (%2$lld failed to save).",
        "sieve.import.none_selected": "Select at least one non-duplicate rule to import.",

        // Compiler & Parser Diagnostics
        "sieve.diag.cond_has_attachment_approx": "Standard RFC 5228 Sieve lacks generic attachment body inspection; approximated via Content-Type \"multipart/mixed\".",
        "sieve.diag.cond_body_omitted": "Condition 'body' requires non-standard extensions and was omitted from the RFC 5228 script.",
        "sieve.diag.cond_category_omitted": "Condition 'category' is Plume-local and was omitted from the Sieve script.",
        "sieve.diag.action_set_category_omitted": "Action 'setCategory' is Plume-local and was omitted.",
        "sieve.diag.action_mark_needs_reply_omitted": "Action 'markNeedsReply' is Plume-local and was omitted.",
        "sieve.diag.rule_skipped_no_conditions": "Rule skipped because it has no RFC 5228–compatible conditions.",
        "sieve.diag.rule_skipped_no_actions": "Rule skipped because it has no server-side Sieve actions.",
        "sieve.diag.rule_disabled_note": "Rule is currently disabled in Plume; exported as active Sieve block.",
        "sieve.diag.default_rule_name": "Sieve Rule #%lld",
        "sieve.diag.script_too_large": "Sieve script exceeds the 512 KB safety limit.",
        "sieve.diag.token_limit_exceeded": "Sieve script exceeds the maximum token limit and was truncated safely.",
        "sieve.diag.nesting_too_deep": "Sieve test nesting exceeds the maximum depth of %lld levels.",
        "sieve.diag.unterminated_string": "Unterminated quoted string or block comment in Sieve script.",
        "sieve.diag.unsupported_test": "Unsupported Sieve test '%@' was skipped.",
        "sieve.diag.unsupported_header": "Header '%@' has no equivalent Plume rule condition and was skipped.",
        "sieve.diag.unsupported_negation": "Negated '%@' clause cannot be represented directly in Plume and was skipped.",
        "sieve.diag.unsupported_matches": "Wildcard pattern '%@' in :matches cannot be mapped cleanly to Ends With.",
        "sieve.diag.unsupported_action": "Unsupported or destructive Sieve action '%@' was skipped for safety.",
        "sieve.diag.unsupported_flag": "IMAP flag '%@' has no Plume action equivalent and was skipped.",
        "sieve.diag.else_ignored": "'else' fallback block is not representable as a flat Plume rule and was skipped.",
        "sieve.diag.mixed_boolean_flattened": "Nested allof/anyof combinators were flattened into the outer rule match mode.",
        "sieve.diag.multi_key_in_allof": "Multiple keys inside an allof test were approximated using the first value.",
        "sieve.diag.skipped_no_valid_conditions": "Skipped: no supported Plume conditions could be extracted.",
        "sieve.diag.skipped_no_valid_actions": "Skipped: no supported non-destructive Plume actions remained.",
        "sieve.diag.skipped_validation": "Skipped: extracted rule failed validation (%@).",
    ]

    public static let zhHansTable: [String: String] = [
        // Settings Header & Studio Sheet Chrome
        "sieve.settings.button": "Sieve",
        "sieve.settings.button_help": "打开 RFC 5228 Sieve 服务端过滤脚本工坊",
        "sieve.studio.title": "RFC 5228 Sieve 脚本工坊",
        "sieve.studio.subtitle": "将 Plume 规则编译为服务端 Sieve 脚本，或导入 Fastmail / Dovecot 过滤规则。",
        "sieve.studio.tab.export": "导出为 Sieve",
        "sieve.studio.tab.import": "从 Sieve 导入",
        "sieve.studio.done": "完成",

        // Export Tab
        "sieve.export.rules_header": "选择导出规则 (%lld/%lld)",
        "sieve.export.select_all": "全选",
        "sieve.export.select_none": "清空",
        "sieve.export.empty_rules_title": "暂无邮件规则",
        "sieve.export.empty_rules_desc": "请先创建规则，或切换到「从 Sieve 导入」加载服务端脚本。",
        "sieve.export.capabilities_header": "所需 Sieve 扩展能力",
        "sieve.export.no_capabilities": "无需额外扩展",
        "sieve.export.warnings_header": "转换诊断说明 (%lld)",
        "sieve.export.script_header": "生成的 Sieve 脚本",
        "sieve.export.summary": "已导出 %lld 条 · 跳过 %lld 条 · %lld 条提示",
        "sieve.export.copy": "复制脚本",
        "sieve.export.copied": "已复制",
        "sieve.export.save": "保存 .sieve…",
        "sieve.export.save_panel_title": "保存 RFC 5228 Sieve 脚本",
        "sieve.export.default_filename": "plume-mail-rules.sieve",
        "sieve.export.save_success": "已保存 Sieve 脚本至 %@。",
        "sieve.export.save_failed": "保存 Sieve 脚本失败：%@",
        "sieve.export.disabled_badge": "已停用",

        // Import Tab
        "sieve.import.open_file": "打开 .sieve 文件…",
        "sieve.import.load_sample": "载入示例",
        "sieve.import.clear": "清空",
        "sieve.import.open_panel_title": "打开 Sieve 过滤脚本",
        "sieve.import.read_failed": "读取 Sieve 文件失败：%@",
        "sieve.import.input_header": "Sieve 脚本输入",
        "sieve.import.input_placeholder": "粘贴 RFC 5228 Sieve 脚本，或点击「载入示例」体验 Fastmail / Dovecot 脚本…",
        "sieve.import.preview_header": "解析规则预览",
        "sieve.import.empty_preview_title": "未检测到 Sieve 规则",
        "sieve.import.empty_preview_desc": "请粘贴 Sieve 脚本或点击「载入示例」查看规则解析与转换诊断。",
        "sieve.import.stat.exact": "%lld 精确",
        "sieve.import.stat.partial": "%lld 部分",
        "sieve.import.stat.duplicate": "%lld 重复",
        "sieve.import.stat.skipped": "%lld 跳过",
        "sieve.import.fidelity.exact": "精确转换",
        "sieve.import.fidelity.partial": "部分转换",
        "sieve.import.fidelity.duplicate": "已存在",
        "sieve.import.fidelity.skipped": "已跳过",
        "sieve.import.confirm": "导入所选 (%lld)",
        "sieve.import.importing": "导入中…",
        "sieve.import.success": "已从 Sieve 脚本导入 %lld 条规则。",
        "sieve.import.partial_save": "已导入 %1$lld 条规则（%2$lld 条保存失败）。",
        "sieve.import.none_selected": "请至少选择一条非重复规则进行导入。",

        // Compiler & Parser Diagnostics
        "sieve.diag.cond_has_attachment_approx": "标准 RFC 5228 不支持通用附件检测，已近似映射为 Content-Type 包含 \"multipart/mixed\"。",
        "sieve.diag.cond_body_omitted": "条件「正文 (body)」依赖非标准扩展，已在 RFC 5228 脚本中省略。",
        "sieve.diag.cond_category_omitted": "条件「智能分类 (category)」仅限 Plume 本地生效，已在 Sieve 脚本中省略。",
        "sieve.diag.action_set_category_omitted": "动作「设置分类」仅限 Plume 本地生效，已省略。",
        "sieve.diag.action_mark_needs_reply_omitted": "动作「标记待回复」仅限 Plume 本地生效，已省略。",
        "sieve.diag.rule_skipped_no_conditions": "规则已跳过：不包含可映射到 RFC 5228 的条件。",
        "sieve.diag.rule_skipped_no_actions": "规则已跳过：不包含可执行的服务端 Sieve 动作。",
        "sieve.diag.rule_disabled_note": "该规则在 Plume 中处于停用状态，导出时已生成为启用块。",
        "sieve.diag.default_rule_name": "Sieve 规则 #%lld",
        "sieve.diag.script_too_large": "Sieve 脚本超出 512 KB 安全限制。",
        "sieve.diag.token_limit_exceeded": "Sieve 脚本超出最大词法单元限制，已安全截断。",
        "sieve.diag.nesting_too_deep": "Sieve 条件嵌套深度超出 %lld 层限制。",
        "sieve.diag.unterminated_string": "Sieve 脚本存在未闭合的引号字符串或块注释。",
        "sieve.diag.unsupported_test": "不支持的 Sieve 条件「%@」已跳过。",
        "sieve.diag.unsupported_header": "邮件头「%@」暂无对应的 Plume 条件字段，已跳过。",
        "sieve.diag.unsupported_negation": "取反条件「%@」无法直接表示为 Plume 规则，已跳过。",
        "sieve.diag.unsupported_matches": ":matches 通配模式「%@」无法精确映射为「结尾匹配」。",
        "sieve.diag.unsupported_action": "为保证安全，不支持或破坏性的 Sieve 动作「%@」已跳过。",
        "sieve.diag.unsupported_flag": "IMAP 标记「%@」暂无对应的 Plume 动作，已跳过。",
        "sieve.diag.else_ignored": "「else」兜底分支无法表示为扁平 Plume 规则，已跳过。",
        "sieve.diag.mixed_boolean_flattened": "嵌套的 allof/anyof 逻辑组合已展平为外层匹配模式。",
        "sieve.diag.multi_key_in_allof": "allof 中的多值匹配已近似取首个值。",
        "sieve.diag.skipped_no_valid_conditions": "已跳过：未能提取出受支持的 Plume 条件。",
        "sieve.diag.skipped_no_valid_actions": "已跳过：没有剩余受支持的非破坏性 Plume 动作。",
        "sieve.diag.skipped_validation": "已跳过：提取的规则未通过校验（%@）。",
    ]

    public static var allKeys: Set<String> {
        Set(enTable.keys)
    }

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        if isZh, let zh = zhHansTable[key] {
            return zh
        }
        return enTable[key] ?? key
    }

    public static func formatted(_ key: String, localeCode: String, _ arguments: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: arguments)
    }
}
