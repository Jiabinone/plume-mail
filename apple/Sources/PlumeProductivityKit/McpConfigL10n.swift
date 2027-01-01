import Foundation
import PlumeModels

public enum McpConfigL10n: Sendable {
    public static let enTable: [String: String] = [
        "mcp.section.title": "AI Agent MCP Server (Claude / Cursor / Agents)",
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
        "mcp.action.copy": "Copy Config",
        "mcp.action.copied": "Copied",
        "mcp.connection.local_hint": "Local Unix Socket",
        "mcp.connection.remote_hint": "Remote Node: %@",
    ]

    public static let zhHansTable: [String: String] = [
        "mcp.section.title": "AI Agent MCP 服务（Claude / Cursor / Agents）",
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
