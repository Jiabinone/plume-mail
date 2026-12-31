use super::tools::{
    MAX_LIST_LIMIT, McpServerConfig, RpcBackend, ToolTier, opt_str, req_str, rpc_request,
    truncate_message_body,
};
use plume_core::{AliasId, DomainTrustLevel, normalize_policy_domain};
use plume_protocol::{
    RpcRequest, SecurityAuditInboxParams, SecurityDeletePolicyParams, SecurityListPoliciesParams,
    SecurityPrivacyStatsParams, SecurityUpsertPolicyParams, TempAliasCreateParams,
    TempAliasIdParams,
};
use serde_json::{Value, json};

const MIN_AUDIT_LIMIT: u64 = 1;
const MAX_AUDIT_LIMIT: u64 = 500;
const DEFAULT_AUDIT_LIMIT: u64 = 200;

const MIN_AUDIT_MAX_FINDINGS: u64 = 1;
const MAX_AUDIT_MAX_FINDINGS: u64 = 50;
const DEFAULT_AUDIT_MAX_FINDINGS: u64 = 20;

const MIN_PRIVACY_TOP_LIMIT: u64 = 1;
const MAX_PRIVACY_TOP_LIMIT: u64 = 25;
const DEFAULT_PRIVACY_TOP_LIMIT: u64 = 8;

const DEFAULT_TEMPMAIL_READ_LIMIT: u64 = 20;

const MIN_TEMPMAIL_TTL_SECS: u64 = 300;
const MAX_TEMPMAIL_TTL_SECS: u64 = 86400;
const DEFAULT_TEMPMAIL_TTL_SECS: u64 = 3600;
const MAX_TEMPMAIL_PREFIX_LEN: usize = 32;

const MIN_DOMAIN_LEN: usize = 3;
const MAX_DOMAIN_LEN: usize = 253;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
enum PolicyActionArg {
    Set,
    Delete,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
enum PolicyLevelArg {
    Set(DomainTrustLevel),
    Clear,
}

/// Permission tier lookup for Security, Privacy, and TempMail MCP tools.
pub fn security_ops_tool_tier(name: &str) -> Option<ToolTier> {
    match name {
        "plume_security_audit"
        | "plume_privacy_stats"
        | "plume_list_tempmail"
        | "plume_read_tempmail_messages" => Some(ToolTier::ReadOnly),
        "plume_set_domain_policy" | "plume_create_tempmail" => Some(ToolTier::Triage),
        _ => None,
    }
}

/// Return MCP `tools/list` descriptors for Security, Privacy, and TempMail tools visible under `config`.
pub fn security_ops_tools(config: &McpServerConfig) -> Vec<Value> {
    let mut tools = vec![
        json!({
            "name": "plume_security_audit",
            "description": "Run a local inbox phishing, authentication (SPF/DKIM/DMARC), and risk audit in a single RPC call.",
            "inputSchema": {
                "type": "object",
                "properties": {
                    "account_id": {
                        "type": "string",
                        "description": "Optional account ID to scope the audit."
                    },
                    "limit": {
                        "type": "integer",
                        "minimum": MIN_AUDIT_LIMIT,
                        "maximum": MAX_AUDIT_LIMIT,
                        "description": "Maximum recent messages to scan (clamped to 1..=500, default 200)."
                    },
                    "max_findings": {
                        "type": "integer",
                        "minimum": MIN_AUDIT_MAX_FINDINGS,
                        "maximum": MAX_AUDIT_MAX_FINDINGS,
                        "description": "Maximum prioritized findings to return (clamped to 1..=50, default 20)."
                    }
                },
                "additionalProperties": false
            }
        }),
        json!({
            "name": "plume_privacy_stats",
            "description": "Retrieve Privacy Shield tracker-blocking statistics combined with configured sender domain trust policies.",
            "inputSchema": {
                "type": "object",
                "properties": {
                    "top_limit": {
                        "type": "integer",
                        "minimum": MIN_PRIVACY_TOP_LIMIT,
                        "maximum": MAX_PRIVACY_TOP_LIMIT,
                        "description": "Maximum top tracker hosts to include (clamped to 1..=25, default 8)."
                    },
                    "level": {
                        "type": "string",
                        "enum": ["trusted", "suspicious", "blocked", "default"],
                        "description": "Optional policy trust level filter (trusted, suspicious, blocked, or default for all)."
                    }
                },
                "additionalProperties": false
            }
        }),
        json!({
            "name": "plume_list_tempmail",
            "description": "List active disposable TempMail aliases (address, domain, expiry, note, message count).",
            "inputSchema": {
                "type": "object",
                "properties": {},
                "additionalProperties": false
            }
        }),
        json!({
            "name": "plume_read_tempmail_messages",
            "description": "Read messages received by a disposable TempMail alias with bounded item count and safe body truncation.",
            "inputSchema": {
                "type": "object",
                "properties": {
                    "alias_id": {
                        "type": "string",
                        "description": "Target TempMail alias ID."
                    },
                    "limit": {
                        "type": "integer",
                        "minimum": 1,
                        "maximum": MAX_LIST_LIMIT,
                        "description": "Maximum messages to return (clamped to 1..=50, default 20)."
                    },
                    "max_body_chars": {
                        "type": "integer",
                        "minimum": 1,
                        "description": "Optional body character cap (clamped to server max_body_chars)."
                    }
                },
                "required": ["alias_id"],
                "additionalProperties": false
            }
        }),
    ];

    if config.allow_triage {
        tools.extend([
            json!({
                "name": "plume_set_domain_policy",
                "description": "Set or delete a sender domain trust/privacy policy (requires --allow-triage).",
                "inputSchema": {
                    "type": "object",
                    "properties": {
                        "domain": {
                            "type": "string",
                            "description": "Bare sender domain (e.g. \"stripe.com\")."
                        },
                        "action": {
                            "type": "string",
                            "enum": ["set", "delete"],
                            "description": "Optional explicit action: \"set\" to upsert or \"delete\" to remove."
                        },
                        "level": {
                            "type": "string",
                            "enum": ["trusted", "suspicious", "blocked", "default", "clear"],
                            "description": "Trust classification (\"trusted\", \"suspicious\", \"blocked\") or \"default\"/\"clear\" to remove policy."
                        },
                        "note": {
                            "type": "string",
                            "description": "Optional note explaining why this policy exists."
                        }
                    },
                    "required": ["domain"],
                    "additionalProperties": false
                }
            }),
            json!({
                "name": "plume_create_tempmail",
                "description": "Create a disposable TempMail alias with validated prefix and bounded TTL (requires --allow-triage).",
                "inputSchema": {
                    "type": "object",
                    "properties": {
                        "prefix": {
                            "type": "string",
                            "description": "Optional local-part prefix (alphanumeric, hyphen, underscore; max 32 chars)."
                        },
                        "domain": {
                            "type": "string",
                            "description": "Optional TempMail domain override."
                        },
                        "note": {
                            "type": "string",
                            "description": "Optional note describing the alias purpose."
                        },
                        "ttl_secs": {
                            "type": "integer",
                            "minimum": MIN_TEMPMAIL_TTL_SECS,
                            "maximum": MAX_TEMPMAIL_TTL_SECS,
                            "description": "Alias lifetime in seconds (clamped to 300..=86400, default 3600)."
                        }
                    },
                    "additionalProperties": false
                }
            }),
        ]);
    }

    tools
}

/// Dispatch a Security, Privacy, or TempMail tool call if `name` is owned by `security_ops`.
pub async fn call_security_ops_tool<B: RpcBackend>(
    name: &str,
    args: &Value,
    config: &McpServerConfig,
    backend: &B,
) -> Option<Result<Value, String>> {
    match name {
        "plume_security_audit" => Some(dispatch_security_audit(args, backend).await),
        "plume_privacy_stats" => Some(dispatch_privacy_stats(args, backend).await),
        "plume_set_domain_policy" => Some(dispatch_set_domain_policy(args, backend).await),
        "plume_list_tempmail" => Some(dispatch_list_tempmail(backend).await),
        "plume_read_tempmail_messages" => {
            Some(dispatch_read_tempmail_messages(args, config, backend).await)
        }
        "plume_create_tempmail" => Some(dispatch_create_tempmail(args, backend).await),
        _ => None,
    }
}

/// Read-only MCP resources exposed by Security, Privacy, and TempMail.
pub fn security_ops_resources() -> Vec<Value> {
    vec![
        json!({
            "uri": "plume://security/audit",
            "name": "Inbox Security Audit",
            "description": "Live local inbox security and phishing audit summary.",
            "mimeType": "application/json"
        }),
        json!({
            "uri": "plume://security/policies",
            "name": "Domain Trust Policies",
            "description": "Configured sender domain trust and privacy policies.",
            "mimeType": "application/json"
        }),
        json!({
            "uri": "plume://tempmail/aliases",
            "name": "TempMail Aliases",
            "description": "Active disposable TempMail aliases.",
            "mimeType": "application/json"
        }),
    ]
}

/// Read a Security, Privacy, or TempMail MCP resource by URI.
pub async fn read_security_ops_resource<B: RpcBackend>(
    uri: &str,
    backend: &B,
) -> Option<Result<Value, (i32, String)>> {
    match uri {
        "plume://security/audit" => {
            let res = match rpc_request(
                "security.audit_inbox",
                SecurityAuditInboxParams {
                    account_id: None,
                    limit: Some(DEFAULT_AUDIT_LIMIT as usize),
                    max_findings: Some(DEFAULT_AUDIT_MAX_FINDINGS as usize),
                },
            ) {
                Ok(req) => backend.call(&req).await.map_err(|e| (-32603, e)),
                Err(e) => Err((-32603, e)),
            };
            Some(res)
        }
        "plume://security/policies" => {
            let res = match rpc_request(
                "security.list_policies",
                SecurityListPoliciesParams { level: None },
            ) {
                Ok(req) => backend.call(&req).await.map_err(|e| (-32603, e)),
                Err(e) => Err((-32603, e)),
            };
            Some(res)
        }
        "plume://tempmail/aliases" => Some(
            backend
                .call(&RpcRequest::new("tempmail.list", json!({})))
                .await
                .map_err(|e| (-32603, e)),
        ),
        _ => None,
    }
}

/// Validates and normalizes a bare domain name for MCP policy and TempMail operations.
pub fn normalize_and_validate_domain(raw: &str) -> Result<String, String> {
    let trimmed = raw.trim();
    if trimmed.is_empty() {
        return Err("invalid params: domain must not be empty".to_owned());
    }
    if trimmed.chars().any(char::is_whitespace) {
        return Err("invalid params: domain must not contain whitespace".to_owned());
    }
    if trimmed.contains('@') {
        return Err(
            "invalid params: domain must not contain '@' (provide a bare domain)".to_owned(),
        );
    }
    if trimmed.contains("://") {
        return Err("invalid params: domain must not contain URL scheme '://'".to_owned());
    }
    if trimmed.contains('/') {
        return Err("invalid params: domain must not contain path '/'".to_owned());
    }
    if !trimmed.contains('.') {
        return Err("invalid params: domain must contain '.' (e.g. example.com)".to_owned());
    }
    if !(MIN_DOMAIN_LEN..=MAX_DOMAIN_LEN).contains(&trimmed.len()) {
        return Err("invalid params: domain length must be 3..=253 characters".to_owned());
    }

    let normalized =
        normalize_policy_domain(trimmed).map_err(|e| format!("invalid params: {e}"))?;
    if !normalized.contains('.') || !(MIN_DOMAIN_LEN..=MAX_DOMAIN_LEN).contains(&normalized.len()) {
        return Err("invalid params: normalized domain is invalid".to_owned());
    }
    Ok(normalized)
}

fn validate_tempmail_prefix(raw: &str) -> Result<String, String> {
    let trimmed = raw.trim();
    if trimmed.is_empty() || trimmed.len() > MAX_TEMPMAIL_PREFIX_LEN {
        return Err(format!(
            "invalid params: prefix length must be 1..={MAX_TEMPMAIL_PREFIX_LEN} characters"
        ));
    }
    if !trimmed
        .chars()
        .all(|c| c.is_ascii_alphanumeric() || c == '-' || c == '_')
    {
        return Err(
            "invalid params: prefix may only contain ASCII letters, digits, '-' or '_'".to_owned(),
        );
    }
    Ok(trimmed.to_owned())
}

fn clamp_u64_param(
    args: &Value,
    key: &str,
    min: u64,
    max: u64,
    default: u64,
) -> Result<u64, String> {
    match args.get(key) {
        None | Some(Value::Null) => Ok(default),
        Some(v) => v.as_u64().map(|n| n.clamp(min, max)).ok_or_else(|| {
            format!("invalid params: parameter '{key}' must be a non-negative integer")
        }),
    }
}

async fn dispatch_security_audit<B: RpcBackend>(
    args: &Value,
    backend: &B,
) -> Result<Value, String> {
    let account_id = opt_str(args, "account_id")
        .or_else(|| opt_str(args, "account"))
        .map(str::to_owned);
    let limit = clamp_u64_param(
        args,
        "limit",
        MIN_AUDIT_LIMIT,
        MAX_AUDIT_LIMIT,
        DEFAULT_AUDIT_LIMIT,
    )? as usize;
    let max_findings = clamp_u64_param(
        args,
        "max_findings",
        MIN_AUDIT_MAX_FINDINGS,
        MAX_AUDIT_MAX_FINDINGS,
        DEFAULT_AUDIT_MAX_FINDINGS,
    )? as usize;

    let req = rpc_request(
        "security.audit_inbox",
        SecurityAuditInboxParams {
            account_id,
            limit: Some(limit),
            max_findings: Some(max_findings),
        },
    )?;
    backend.call(&req).await
}

async fn dispatch_privacy_stats<B: RpcBackend>(args: &Value, backend: &B) -> Result<Value, String> {
    let top_limit = clamp_u64_param(
        args,
        "top_limit",
        MIN_PRIVACY_TOP_LIMIT,
        MAX_PRIVACY_TOP_LIMIT,
        DEFAULT_PRIVACY_TOP_LIMIT,
    )? as usize;

    let level = match opt_str(args, "level") {
        None => None,
        Some(raw) => match raw.to_ascii_lowercase().as_str() {
            "trusted" => Some(DomainTrustLevel::Trusted),
            "suspicious" => Some(DomainTrustLevel::Suspicious),
            "blocked" => Some(DomainTrustLevel::Blocked),
            "default" | "all" => None,
            other => {
                return Err(format!(
                    "invalid params: unsupported level '{other}'; expected 'trusted', 'suspicious', 'blocked', or 'default'"
                ));
            }
        },
    };

    let stats_req = rpc_request(
        "security.privacy_stats",
        SecurityPrivacyStatsParams {
            top_limit: Some(top_limit),
        },
    )?;
    let stats = backend.call(&stats_req).await?;

    let policies_req = rpc_request(
        "security.list_policies",
        SecurityListPoliciesParams { level },
    )?;
    let policies = backend.call(&policies_req).await?;

    Ok(json!({
        "privacy_stats": stats,
        "policies": policies,
    }))
}

fn parse_policy_action_and_level(
    args: &Value,
) -> Result<(Option<PolicyActionArg>, Option<PolicyLevelArg>), String> {
    let action = match opt_str(args, "action") {
        None => None,
        Some(raw) => match raw.to_ascii_lowercase().as_str() {
            "set" => Some(PolicyActionArg::Set),
            "delete" => Some(PolicyActionArg::Delete),
            other => {
                return Err(format!(
                    "invalid params: unsupported action '{other}'; expected 'set' or 'delete'"
                ));
            }
        },
    };

    let level = match opt_str(args, "level") {
        None => None,
        Some(raw) => match raw.to_ascii_lowercase().as_str() {
            "trusted" => Some(PolicyLevelArg::Set(DomainTrustLevel::Trusted)),
            "suspicious" => Some(PolicyLevelArg::Set(DomainTrustLevel::Suspicious)),
            "blocked" => Some(PolicyLevelArg::Set(DomainTrustLevel::Blocked)),
            "default" | "clear" => Some(PolicyLevelArg::Clear),
            other => {
                return Err(format!(
                    "invalid params: unsupported level '{other}'; expected 'trusted', 'suspicious', 'blocked', 'default', or 'clear'"
                ));
            }
        },
    };

    Ok((action, level))
}

async fn dispatch_set_domain_policy<B: RpcBackend>(
    args: &Value,
    backend: &B,
) -> Result<Value, String> {
    let raw_domain = req_str(args, "domain").map_err(|e| format!("invalid params: {e}"))?;
    let domain = normalize_and_validate_domain(raw_domain)?;
    let (action, level) = parse_policy_action_and_level(args)?;
    let note = opt_str(args, "note").map(str::to_owned);

    match (action, level) {
        (Some(PolicyActionArg::Delete), _)
        | (None, Some(PolicyLevelArg::Clear))
        | (Some(PolicyActionArg::Set), Some(PolicyLevelArg::Clear)) => {
            let req = rpc_request(
                "security.delete_policy",
                SecurityDeletePolicyParams { domain },
            )?;
            backend.call(&req).await
        }
        (Some(PolicyActionArg::Set), Some(PolicyLevelArg::Set(trust_level)))
        | (None, Some(PolicyLevelArg::Set(trust_level))) => {
            let req = rpc_request(
                "security.upsert_policy",
                SecurityUpsertPolicyParams {
                    domain,
                    level: trust_level,
                    note,
                },
            )?;
            backend.call(&req).await
        }
        (Some(PolicyActionArg::Set), None) => Err(
            "invalid params: parameter 'level' is required when action is 'set' (trusted, suspicious, blocked, default, clear)"
                .to_owned(),
        ),
        (None, None) => Err(
            "invalid params: provide 'level' (trusted, suspicious, blocked, default, clear) or 'action' (set, delete)"
                .to_owned(),
        ),
    }
}

async fn dispatch_list_tempmail<B: RpcBackend>(backend: &B) -> Result<Value, String> {
    backend
        .call(&RpcRequest::new("tempmail.list", json!({})))
        .await
}

async fn dispatch_read_tempmail_messages<B: RpcBackend>(
    args: &Value,
    config: &McpServerConfig,
    backend: &B,
) -> Result<Value, String> {
    let alias_id = req_str(args, "alias_id").map_err(|e| format!("invalid params: {e}"))?;
    let limit = clamp_u64_param(
        args,
        "limit",
        1,
        MAX_LIST_LIMIT as u64,
        DEFAULT_TEMPMAIL_READ_LIMIT,
    )? as usize;
    let cap_max = config.max_body_chars.max(1) as u64;
    let max_chars = clamp_u64_param(args, "max_body_chars", 1, cap_max, cap_max)? as usize;

    let req = rpc_request(
        "tempmail.messages",
        TempAliasIdParams {
            alias_id: AliasId::new(alias_id),
        },
    )?;
    let mut val = backend.call(&req).await?;
    bound_tempmail_messages(&mut val, limit, max_chars);
    Ok(val)
}

fn bound_tempmail_messages(val: &mut Value, limit: usize, max_chars: usize) {
    match val {
        Value::Array(items) => {
            items.truncate(limit);
            for item in items.iter_mut() {
                truncate_message_body(item, max_chars);
            }
        }
        Value::Object(obj) => {
            for key in ["messages", "items"] {
                if let Some(Value::Array(items)) = obj.get_mut(key) {
                    items.truncate(limit);
                    for item in items.iter_mut() {
                        truncate_message_body(item, max_chars);
                    }
                    break;
                }
            }
        }
        _ => {}
    }
}

async fn dispatch_create_tempmail<B: RpcBackend>(
    args: &Value,
    backend: &B,
) -> Result<Value, String> {
    let prefix = match opt_str(args, "prefix") {
        Some(raw) => Some(validate_tempmail_prefix(raw)?),
        None => None,
    };
    let domain = match opt_str(args, "domain") {
        Some(raw) => Some(normalize_and_validate_domain(raw)?),
        None => None,
    };
    let note = opt_str(args, "note").map(str::to_owned);
    let ttl_secs = clamp_u64_param(
        args,
        "ttl_secs",
        MIN_TEMPMAIL_TTL_SECS,
        MAX_TEMPMAIL_TTL_SECS,
        DEFAULT_TEMPMAIL_TTL_SECS,
    )?;

    let req = rpc_request(
        "tempmail.create",
        TempAliasCreateParams {
            domain,
            prefix,
            note,
            ttl_secs,
        },
    )?;
    backend.call(&req).await
}
