import Foundation
import PlumeModels

public enum McpConfigL10n: Sendable {
    public static let enTable: [String: String] = [
        "mcp.section.title": "External MCP Clients",
        "mcp.section.footer": "Runs over local JSON-RPC 2.0 stdio via plume mcp. Credentials stay isolated inside plume daemon.",
        "mcp.badge.zero_creds": "Zero Credential Exposure",
        "mcp.client.label": "Target Client",
        "mcp.client.claude": "Claude Desktop",
        "mcp.client.cursor": "Cursor",
        "mcp.client.generic": "Generic MCP",
        "mcp.tier.readonly.label": "Read-Only Tools (Default)",
        "mcp.tier.readonly.badge": "Always On",
        "mcp.tier.triage.label": "Allow Triage (Flag, Move, Snooze, Follow-Up)",
        "mcp.tier.send.label": "Allow Send (Idempotency Key + ≥5s Undo Window)",
        "mcp.preview.title": "MCP Configuration JSON",
        "mcp.preview.expand": "Show JSON",
        "mcp.preview.collapse": "Hide JSON",
        "mcp.permission.triage": "This configuration can organize mail.",
        "mcp.permission.send": "This configuration can send mail.",
        "mcp.permission.triage_and_send": "This configuration can organize and send mail.",
        "mcp.action.copy": "Copy Config",
        "mcp.action.copied": "Copied",
        "mcp.connection.local_hint": "Local Unix Socket",
        "mcp.connection.remote_hint": "Remote Node: %@",
    ]

    public static let zhHansTable: [String: String] = [
        "mcp.section.title": "外部 MCP 客户端",
        "mcp.section.footer": "通过 plume mcp 的本地 JSON-RPC 2.0 stdio 协议接入，账号凭据始终隔离在 plume daemon 内部。",
        "mcp.badge.zero_creds": "零凭据暴露",
        "mcp.client.label": "目标客户端",
        "mcp.client.claude": "Claude Desktop",
        "mcp.client.cursor": "Cursor",
        "mcp.client.generic": "通用 MCP",
        "mcp.tier.readonly.label": "只读工具（默认启用）",
        "mcp.tier.readonly.badge": "始终开启",
        "mcp.tier.triage.label": "允许整理操作（标星、移动、延后、跟进）",
        "mcp.tier.send.label": "允许发信（强制幂等键 + ≥5秒撤回窗口）",
        "mcp.preview.title": "MCP 配置 JSON",
        "mcp.preview.expand": "展开配置",
        "mcp.preview.collapse": "收起配置",
        "mcp.permission.triage": "此配置允许整理邮件。",
        "mcp.permission.send": "此配置允许发送邮件。",
        "mcp.permission.triage_and_send": "此配置允许整理和发送邮件。",
        "mcp.action.copy": "复制配置",
        "mcp.action.copied": "已复制",
        "mcp.connection.local_hint": "本地 Unix Socket",
        "mcp.connection.remote_hint": "远程节点：%@",
    ]

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        if isZh, let zh = zhHansTable[key] {
            return zh
        }
        if let en = enTable[key] {
            return en
        }
        return key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }
}
