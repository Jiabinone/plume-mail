use super::accounts::{build_backend, resolve_account_secret};
use super::ai_stream::is_cjk_output;
use super::{emit_counts, map_store_err, parse_params, resolve_move_target};
use crate::DaemonState;
use plume_ai::AiClient;
use plume_core::{
    AccountId, AiScenario, MailRule, MessageFlagsUpdate, RuleAction, RuleActionKind,
    RuleAffectedMessage, RuleCondition, RuleConditionField, RuleConditionOp, RuleMatchMode,
    validate_rule,
};
use plume_protocol::{
    AiParseRuleParams, AiParseRuleResult, DaemonEvent, ERR_INTERNAL, ERR_INVALID_PARAMS,
    RpcResponse, RuleDeleteParams, RulePreviewParams, RuleRunParams, RuleUpsertParams,
};
use serde_json::{Value, json};
use std::sync::Arc;

pub(super) async fn handle_rules_list(state: &Arc<DaemonState>, id: String) -> RpcResponse {
    match state.store.list_mail_rules().await {
        Ok(list) => RpcResponse::ok(id, serde_json::to_value(list).unwrap_or(Value::Null)),
        Err(e) => map_store_err(&id, e),
    }
}

pub(super) async fn handle_rules_upsert(
    state: &Arc<DaemonState>,
    id: &str,
    params: Value,
) -> RpcResponse {
    let mut p: RuleUpsertParams = match parse_params(params) {
        Ok(v) => v,
        Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
    };
    let now = time::OffsetDateTime::now_utc().unix_timestamp();
    if p.rule.id.trim().is_empty() {
        p.rule.id = uuid::Uuid::new_v4().to_string();
    } else {
        p.rule.id = p.rule.id.trim().to_owned();
    }
    if p.rule.created_at_ts <= 0 {
        p.rule.created_at_ts = now;
    }
    p.rule.updated_at_ts = now;

    plume_core::normalize_rule(&mut p.rule);

    if let Err(reason) = validate_rule(&p.rule) {
        return RpcResponse::err(id, ERR_INVALID_PARAMS, reason);
    }

    match state.store.upsert_mail_rule(p.rule, now).await {
        Ok(saved) => RpcResponse::ok(id, serde_json::to_value(saved).unwrap_or(Value::Null)),
        Err(e) => map_store_err(id, e),
    }
}

pub(super) async fn handle_rules_delete(
    state: &Arc<DaemonState>,
    id: &str,
    params: Value,
) -> RpcResponse {
    let p: RuleDeleteParams = match parse_params(params) {
        Ok(v) => v,
        Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
    };
    let rule_id = p.rule_id.trim().to_owned();
    if rule_id.is_empty() {
        return RpcResponse::err(id, ERR_INVALID_PARAMS, "rule_id must not be empty");
    }
    match state.store.delete_mail_rule(rule_id).await {
        Ok(deleted) => RpcResponse::ok(id, json!({ "deleted": deleted })),
        Err(e) => map_store_err(id, e),
    }
}

pub(super) async fn handle_rules_preview(
    state: &Arc<DaemonState>,
    id: &str,
    params: Value,
) -> RpcResponse {
    let mut p: RulePreviewParams = match parse_params(params) {
        Ok(v) => v,
        Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
    };
    plume_core::normalize_rule(&mut p.rule);
    if let Err(reason) = validate_rule(&p.rule) {
        return RpcResponse::err(id, ERR_INVALID_PARAMS, reason);
    }
    let limit = p.limit.unwrap_or(8).clamp(1, 50);
    match state.store.preview_mail_rule(p.rule, limit).await {
        Ok(preview) => RpcResponse::ok(id, serde_json::to_value(preview).unwrap_or(Value::Null)),
        Err(e) => map_store_err(id, e),
    }
}

async fn propagate_rule_actions_remote(
    state: &Arc<DaemonState>,
    affected_messages: &[RuleAffectedMessage],
) {
    if state.config.demo_mode || affected_messages.is_empty() {
        return;
    }

    let mut by_account: std::collections::HashMap<AccountId, Vec<&RuleAffectedMessage>> =
        std::collections::HashMap::new();
    for item in affected_messages {
        if item.uid.0 >= 0x7000_0000 {
            continue;
        }
        if item.marked_read || item.starred || item.moved_to_folder.is_some() {
            by_account
                .entry(item.account_id.clone())
                .or_default()
                .push(item);
        }
    }

    for (account_id, items) in by_account {
        let Ok(cfg) = state.store.get_account_config(account_id.clone()).await else {
            continue;
        };
        let Ok(secret) = resolve_account_secret(state, &cfg).await else {
            continue;
        };
        let Ok(backend) = build_backend(&cfg, secret) else {
            continue;
        };
        let folders = state
            .store
            .list_folders(Some(account_id.clone()))
            .await
            .unwrap_or_default();

        for item in items {
            if item.marked_read || item.starred {
                let flags = MessageFlagsUpdate {
                    read: item.marked_read.then_some(true),
                    starred: item.starred.then_some(true),
                    needs_reply: None,
                    pinned: None,
                };
                if let Err(err) = backend
                    .set_flags(&item.original_folder, item.uid, flags)
                    .await
                {
                    tracing::warn!(
                        account = %account_id,
                        message_id = %item.message_id,
                        error = %err,
                        "best-effort remote flag update for mail rule failed"
                    );
                }
            }
            if let Some(target) = &item.moved_to_folder {
                let resolved_target = resolve_move_target(&folders, target);
                if resolved_target != item.original_folder
                    && let Err(err) = backend
                        .move_message(&item.original_folder, &resolved_target, item.uid)
                        .await
                {
                    tracing::warn!(
                        account = %account_id,
                        message_id = %item.message_id,
                        dest = %resolved_target,
                        error = %err,
                        "best-effort remote move for mail rule failed"
                    );
                }
            }
        }
        backend.close().await;
    }
}

pub(super) async fn handle_rules_run(
    state: &Arc<DaemonState>,
    id: &str,
    params: Value,
) -> RpcResponse {
    let p: RuleRunParams = match parse_params(params) {
        Ok(v) => v,
        Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
    };
    let rule_id = p.rule_id.trim().to_owned();
    if rule_id.is_empty() {
        return RpcResponse::err(id, ERR_INVALID_PARAMS, "rule_id must not be empty");
    }
    let now = time::OffsetDateTime::now_utc().unix_timestamp();

    match state.store.apply_mail_rule_to_existing(rule_id, now).await {
        Ok(run_res) => {
            propagate_rule_actions_remote(state, &run_res.affected_messages).await;

            if run_res.affected_messages.len() <= 20 {
                for item in &run_res.affected_messages {
                    let _ = state.events_tx.send(DaemonEvent::MessageUpdated {
                        message_id: item.message_id.clone(),
                        account_id: item.account_id.clone(),
                    });
                }
            } else {
                let mut emitted_accounts = std::collections::HashSet::new();
                for item in &run_res.affected_messages {
                    if emitted_accounts.insert(item.account_id.clone()) {
                        let _ = state.events_tx.send(DaemonEvent::MessageUpdated {
                            message_id: item.message_id.clone(),
                            account_id: item.account_id.clone(),
                        });
                    }
                }
            }

            emit_counts(state).await;
            RpcResponse::ok(id, serde_json::to_value(run_res).unwrap_or(Value::Null))
        }
        Err(e) => map_store_err(id, e),
    }
}

pub(super) fn extract_ascii_email_or_domain(prompt: &str) -> (Option<String>, Option<String>) {
    let mut email_found: Option<String> = None;
    let mut domain_found: Option<String> = None;

    for raw in prompt.split(|c: char| {
        c.is_whitespace()
            || matches!(
                c,
                ',' | ';'
                    | ':'
                    | '"'
                    | '\''
                    | '('
                    | ')'
                    | '['
                    | ']'
                    | '<'
                    | '>'
                    | '，'
                    | '。'
                    | '、'
                    | '「'
                    | '」'
                    | '『'
                    | '』'
                    | '（'
                    | '）'
            )
    }) {
        let token = raw.trim_matches(|c: char| c == '.' || c == '/' || c == '?');
        if token.len() < 4 || !token.is_ascii() {
            continue;
        }
        if let Some((local, domain)) = token.split_once('@') {
            if !local.is_empty()
                && domain.contains('.')
                && domain
                    .chars()
                    .all(|c| c.is_ascii_alphanumeric() || c == '.' || c == '-')
            {
                email_found = Some(token.to_ascii_lowercase());
                break;
            }
        } else if domain_found.is_none()
            && token.contains('.')
            && token
                .chars()
                .all(|c| c.is_ascii_alphanumeric() || c == '.' || c == '-')
        {
            let parts: Vec<&str> = token.split('.').collect();
            if parts.len() >= 2
                && parts.iter().all(|p| !p.is_empty())
                && parts.last().is_some_and(|tld| {
                    tld.len() >= 2 && tld.chars().all(|c| c.is_ascii_alphabetic())
                })
            {
                domain_found = Some(token.to_ascii_lowercase());
            }
        }
    }

    (email_found, domain_found)
}

fn is_category_action_target(lower: &str, terms: &[&str]) -> bool {
    let action_markers = [
        "归类为",
        "分类为",
        "设为",
        "标记为",
        "set category",
        "category to",
        "categorize as",
        "classify as",
        "mark as",
    ];
    for marker in action_markers {
        if let Some(pos) = lower.find(marker) {
            let tail: String = lower[pos + marker.len()..].chars().take(24).collect();
            if terms.iter().any(|t| tail.contains(t)) {
                return true;
            }
        }
    }
    false
}

fn demo_parse_mail_rule(
    prompt: &str,
    account_id: Option<AccountId>,
    target_language: Option<&str>,
    now: i64,
) -> (MailRule, String) {
    let trimmed = prompt.trim();
    let lower = trimmed.to_ascii_lowercase();
    let is_cjk = is_cjk_output(target_language, trimmed, "");

    let match_mode = if trimmed.contains("或者")
        || trimmed.contains("任一")
        || trimmed.contains("满足任意")
        || lower.contains(" or ")
        || lower.contains("any of")
    {
        RuleMatchMode::Any
    } else {
        RuleMatchMode::All
    };

    let mut conditions: Vec<RuleCondition> = Vec::new();
    let (email_opt, domain_opt) = extract_ascii_email_or_domain(trimmed);
    if let Some(email) = email_opt {
        conditions.push(RuleCondition {
            field: RuleConditionField::From,
            op: RuleConditionOp::Equals,
            value: email,
        });
    } else if let Some(domain) = domain_opt {
        conditions.push(RuleCondition {
            field: RuleConditionField::FromDomain,
            op: RuleConditionOp::Equals,
            value: domain,
        });
    } else {
        for (needle, domain) in [
            ("github", "github.com"),
            ("stripe", "stripe.com"),
            ("aliyun", "aliyun.com"),
            ("阿里云", "aliyun.com"),
            ("navicat", "navicat.com.cn"),
            ("apple", "apple.com"),
        ] {
            if lower.contains(needle) || trimmed.contains(needle) {
                conditions.push(RuleCondition {
                    field: RuleConditionField::FromDomain,
                    op: RuleConditionOp::Equals,
                    value: domain.to_owned(),
                });
                break;
            }
        }
    }

    // Subject keyword hints
    let subject_keywords = [
        ("invoice", "Invoice"),
        ("发票", "发票"),
        ("账单", "账单"),
        ("receipt", "Receipt"),
        ("security", "security"),
        ("安全", "安全"),
        ("verification", "verification"),
        ("验证码", "验证码"),
        ("flash sale", "Flash Sale"),
        ("大促", "大促"),
    ];
    for (needle, val) in subject_keywords {
        if lower.contains(needle) || trimmed.contains(needle) {
            conditions.push(RuleCondition {
                field: RuleConditionField::Subject,
                op: RuleConditionOp::Contains,
                value: val.to_owned(),
            });
            break;
        }
    }

    if trimmed.contains("附件") || lower.contains("attachment") {
        conditions.push(RuleCondition {
            field: RuleConditionField::HasAttachment,
            op: RuleConditionOp::Is,
            value: "true".to_owned(),
        });
    }

    if trimmed.contains("退订") || lower.contains("unsubscribe") {
        conditions.push(RuleCondition {
            field: RuleConditionField::HasUnsubscribe,
            op: RuleConditionOp::Is,
            value: "true".to_owned(),
        });
    }

    // Category as condition (only when not solely used as action target)
    let promo_terms = ["推广", "促销", "广告", "promotion", "promo"];
    let news_terms = ["资讯", "订阅", "简报", "newsletter"];
    let primary_terms = ["主要", "聚焦", "primary"];
    let updates_terms = ["动态", "通知", "updates"];

    let promo_is_action = is_category_action_target(&lower, &promo_terms);
    let news_is_action = is_category_action_target(&lower, &news_terms);
    let primary_is_action = is_category_action_target(&lower, &primary_terms);
    let updates_is_action = is_category_action_target(&lower, &updates_terms);

    if !promo_is_action
        && promo_terms
            .iter()
            .any(|t| lower.contains(t) || trimmed.contains(t))
    {
        conditions.push(RuleCondition {
            field: RuleConditionField::Category,
            op: RuleConditionOp::Is,
            value: "promotions".to_owned(),
        });
    } else if !news_is_action
        && news_terms
            .iter()
            .any(|t| lower.contains(t) || trimmed.contains(t))
    {
        conditions.push(RuleCondition {
            field: RuleConditionField::Category,
            op: RuleConditionOp::Is,
            value: "newsletters".to_owned(),
        });
    } else if !updates_is_action
        && updates_terms
            .iter()
            .any(|t| lower.contains(t) || trimmed.contains(t))
    {
        conditions.push(RuleCondition {
            field: RuleConditionField::Category,
            op: RuleConditionOp::Is,
            value: "updates".to_owned(),
        });
    }

    if conditions.is_empty() {
        let fallback_val: String = trimmed.chars().take(40).collect();
        conditions.push(RuleCondition {
            field: RuleConditionField::Subject,
            op: RuleConditionOp::Contains,
            value: fallback_val,
        });
    }

    let mut actions: Vec<RuleAction> = Vec::new();
    if trimmed.contains("已读")
        || lower.contains("mark read")
        || lower.contains("mark as read")
        || lower.contains("marked read")
        || lower.contains("marked as read")
        || lower.contains("as read")
    {
        actions.push(RuleAction {
            kind: RuleActionKind::MarkRead,
            value: None,
        });
    }
    if trimmed.contains("标星")
        || trimmed.contains("星标")
        || trimmed.contains("加星")
        || lower.contains("star")
        || lower.contains("flag")
    {
        actions.push(RuleAction {
            kind: RuleActionKind::Star,
            value: None,
        });
    }
    if trimmed.contains("归档") || lower.contains("archive") {
        actions.push(RuleAction {
            kind: RuleActionKind::Archive,
            value: None,
        });
    }
    if primary_is_action {
        actions.push(RuleAction {
            kind: RuleActionKind::SetCategory,
            value: Some("primary".to_owned()),
        });
    } else if promo_is_action {
        actions.push(RuleAction {
            kind: RuleActionKind::SetCategory,
            value: Some("promotions".to_owned()),
        });
    } else if news_is_action {
        actions.push(RuleAction {
            kind: RuleActionKind::SetCategory,
            value: Some("newsletters".to_owned()),
        });
    } else if updates_is_action {
        actions.push(RuleAction {
            kind: RuleActionKind::SetCategory,
            value: Some("updates".to_owned()),
        });
    }
    if trimmed.contains("待回复")
        || trimmed.contains("需要回复")
        || lower.contains("needs reply")
        || lower.contains("needs_reply")
    {
        actions.push(RuleAction {
            kind: RuleActionKind::MarkNeedsReply,
            value: Some("true".to_owned()),
        });
    }

    if actions.is_empty() {
        actions.push(RuleAction {
            kind: RuleActionKind::Star,
            value: None,
        });
    }

    let short_title: String = trimmed.chars().take(36).collect();
    let name = if is_cjk {
        format!("智能规则：{short_title}")
    } else {
        format!("Smart Rule: {short_title}")
    };
    let explanation = if is_cjk {
        format!(
            "根据你的描述生成了包含 {} 条条件和 {} 项动作的规则草稿，保存前可先预览匹配结果。",
            conditions.len(),
            actions.len()
        )
    } else {
        format!(
            "Drafted a rule with {} condition(s) and {} action(s). Review the live preview before saving.",
            conditions.len(),
            actions.len()
        )
    };

    let rule = MailRule {
        id: uuid::Uuid::new_v4().to_string(),
        name,
        enabled: true,
        account_id,
        match_mode,
        conditions,
        actions,
        stop_processing: false,
        priority: 0,
        hit_count: 0,
        last_hit_ts: None,
        created_at_ts: now,
        updated_at_ts: now,
    };
    (rule, explanation)
}

pub(super) async fn handle_ai_parse_rule(
    state: &Arc<DaemonState>,
    id: &str,
    params: Value,
) -> RpcResponse {
    let p: AiParseRuleParams = match parse_params(params) {
        Ok(v) => v,
        Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
    };
    let prompt = p.prompt.trim();
    if prompt.is_empty() {
        return RpcResponse::err(id, ERR_INVALID_PARAMS, "prompt must not be empty");
    }

    let settings = state.store.get_settings().await.unwrap_or_default();
    let (effective_ai, _) = settings.ai.resolved_for_scenario(AiScenario::Triage);
    let output_lang = effective_ai.resolved_output_language(p.target_language.as_deref());
    let now = time::OffsetDateTime::now_utc().unix_timestamp();

    let (mut rule, explanation) = if settings.ai.is_configured() {
        let api_key = settings
            .ai
            .api_key_vault_id
            .as_deref()
            .and_then(|k| state.vault.get(k).ok());
        let client = match AiClient::for_scenario(&settings.ai, api_key, AiScenario::Triage) {
            Ok(c) => c,
            Err(e) => return RpcResponse::err(id, ERR_INTERNAL, e.to_string()),
        };
        let available_folders: Vec<String> = {
            let mut seen = std::collections::HashSet::new();
            state
                .store
                .list_folders(p.account_id.clone())
                .await
                .unwrap_or_default()
                .into_iter()
                .map(|f| f.path.0)
                .filter(|path| seen.insert(path.clone()))
                .take(30)
                .collect()
        };
        match client
            .parse_mail_rule(
                prompt,
                p.account_id.clone(),
                &available_folders,
                output_lang.as_deref(),
            )
            .await
        {
            Ok(res) => res,
            Err(plume_core::CoreError::InvalidArgument(msg)) => {
                return RpcResponse::err(id, ERR_INVALID_PARAMS, msg);
            }
            Err(e) => return RpcResponse::err(id, ERR_INTERNAL, e.to_string()),
        }
    } else if state.config.demo_mode {
        demo_parse_mail_rule(prompt, p.account_id.clone(), output_lang.as_deref(), now)
    } else {
        return RpcResponse::err(
            id,
            ERR_INVALID_PARAMS,
            "AI Assistant is disabled. Enable and configure an OpenAI-compatible endpoint in Settings -> AI.",
        );
    };

    plume_core::normalize_rule(&mut rule);

    if let Err(reason) = validate_rule(&rule) {
        return RpcResponse::err(id, ERR_INVALID_PARAMS, reason);
    }

    let preview = match state.store.preview_mail_rule(rule.clone(), 8).await {
        Ok(pv) => pv,
        Err(e) => return map_store_err(id, e),
    };

    RpcResponse::ok(
        id,
        serde_json::to_value(AiParseRuleResult {
            rule,
            explanation,
            preview,
        })
        .unwrap_or(Value::Null),
    )
}
