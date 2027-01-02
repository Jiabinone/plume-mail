use super::ai_resilience::resolve_fallback_api_key;
use super::ai_stream::{build_ai_cache_key_and_lang, is_cjk_output, resolve_ai_api_key};
use super::{emit_counts, map_store_err, ok_serialized, parse_params, serialize_rpc_value};
use crate::DaemonState;
use plume_ai::{AiClient, detect_local_clis};
use plume_core::{AiScenario, MailCategory, MessageId};
use plume_protocol::{
    AiClassifyMessageParams, AiClassifyMessageResult, AiConfigDraftParams,
    AiDigestSubscriptionsParams, AiDigestSubscriptionsResult, AiDraftReplyResult,
    AiListModelsResult, AiMessageParams, AiSubscriptionDigestItem, AiTranslateResult, DaemonEvent,
    ERR_INTERNAL, ERR_INVALID_PARAMS, RpcResponse,
};
use plume_store::ListMessagesQuery;
use serde_json::Value;
use std::sync::Arc;

pub(super) async fn dispatch(
    state: &Arc<DaemonState>,
    id: String,
    method: &str,
    params: Value,
) -> RpcResponse {
    match method {
        "ai.detect_clis" => {
            let clis = detect_local_clis();
            RpcResponse::ok(id, serde_json::to_value(clis).unwrap_or(Value::Null))
        }
        "ai.list_models" => {
            let p: AiConfigDraftParams = match parse_params(params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            let api_key = resolve_ai_api_key(state, &p.config, p.api_key_plaintext).await;
            let fallback_key = resolve_fallback_api_key(state, &p.config);
            let client = match AiClient::new(p.config, api_key) {
                Ok(c) => c.with_fallback_key(fallback_key),
                Err(e) => return RpcResponse::err(id, ERR_INTERNAL, e.to_string()),
            };
            match client.list_models().await {
                Ok(models) => RpcResponse::ok(
                    id,
                    serde_json::to_value(AiListModelsResult { models }).unwrap_or(Value::Null),
                ),
                Err(e) => RpcResponse::err(id, ERR_INTERNAL, e.to_string()),
            }
        }
        "ai.test" => {
            let p: AiConfigDraftParams = match parse_params(params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            let api_key = resolve_ai_api_key(state, &p.config, p.api_key_plaintext).await;
            let fallback_key = resolve_fallback_api_key(state, &p.config);
            let client = match AiClient::new(p.config, api_key) {
                Ok(c) => c.with_fallback_key(fallback_key),
                Err(e) => return RpcResponse::err(id, ERR_INTERNAL, e.to_string()),
            };
            let result = client.test_connection().await;
            RpcResponse::ok(id, serde_json::to_value(result).unwrap_or(Value::Null))
        }
        _ => unreachable!("unexpected rpc method routed to submodule: {method}"),
    }
}

pub(super) async fn handle_ai_rpc(
    state: &Arc<DaemonState>,
    id: &str,
    method: &str,
    params: Value,
) -> RpcResponse {
    let p: AiMessageParams = match parse_params(params) {
        Ok(v) => v,
        Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
    };
    let detail = match state
        .store
        .get_message_detail(p.message_id.clone(), false, true)
        .await
    {
        Ok(d) => d,
        Err(e) => return map_store_err(id, e),
    };
    let settings = state.store.get_settings().await.unwrap_or_default();
    let scenario = match method {
        "ai.translate" => AiScenario::Translation,
        "ai.summarize" | "ai.extract_todos" => AiScenario::Analysis,
        _ => AiScenario::Compose,
    };
    let (cache_key, output_lang) = build_ai_cache_key_and_lang(
        method,
        scenario,
        &p.message_id,
        &settings,
        p.target_language.as_deref(),
        p.output_language.as_deref(),
    );
    if method != "ai.draft_reply"
        && let Ok(Some(cached)) = state.store.get_ai_cache(cache_key.clone()).await
        && let Ok(val) = serde_json::from_str::<Value>(&cached)
    {
        return RpcResponse::ok(id, val);
    }

    // If AI is configured & enabled, call real OpenAI-compatible API; in demo mode provide deterministic local fallback.
    if settings.ai.enabled {
        let api_key = settings
            .ai
            .api_key_vault_id
            .as_deref()
            .and_then(|k| state.vault.get(k).ok());
        let fallback_key = resolve_fallback_api_key(state, &settings.ai);
        let client = match AiClient::for_scenario(&settings.ai, api_key, scenario) {
            Ok(c) => c.with_fallback_key(fallback_key),
            Err(e) => return RpcResponse::err(id, ERR_INTERNAL, e.to_string()),
        };
        let result_val = match method {
            "ai.summarize" => client
                .summarize(
                    &detail.summary.subject,
                    &detail.text_body,
                    output_lang.as_deref(),
                )
                .await
                .map_err(|e| e.to_string())
                .and_then(serialize_rpc_value),
            "ai.translate" => {
                let lang = p
                    .target_language
                    .unwrap_or_else(|| settings.ai.target_language.clone());
                client
                    .translate(&detail.summary.subject, &detail.text_body, &lang)
                    .await
                    .map_err(|e| e.to_string())
                    .and_then(|(s, b)| {
                        serialize_rpc_value(AiTranslateResult {
                            target_language: lang,
                            translated_subject: s,
                            translated_body: b,
                        })
                    })
            }
            "ai.extract_todos" => client
                .extract_todos(
                    &detail.summary.subject,
                    &detail.text_body,
                    output_lang.as_deref(),
                )
                .await
                .map_err(|e| e.to_string())
                .and_then(serialize_rpc_value),
            _ => client
                .draft_reply(
                    &detail.summary.subject,
                    detail.summary.from.display_label(),
                    &detail.text_body,
                    p.instruction.as_deref(),
                    output_lang.as_deref(),
                )
                .await
                .map_err(|e| e.to_string())
                .and_then(|(s, b)| {
                    serialize_rpc_value(AiDraftReplyResult {
                        subject: s,
                        body: b,
                    })
                }),
        };
        return match result_val {
            Ok(v) => {
                if method != "ai.draft_reply" {
                    let _ = state
                        .store
                        .set_ai_cache(cache_key, method.to_owned(), v.to_string())
                        .await;
                }
                RpcResponse::ok(id, v)
            }
            Err(e) => RpcResponse::err(id, ERR_INTERNAL, e),
        };
    }

    if state.config.demo_mode {
        let is_cjk = match output_lang.as_deref() {
            Some(lang) if lang.to_ascii_lowercase().starts_with("zh") => true,
            Some(_) => false,
            None => detail
                .summary
                .subject
                .chars()
                .chain(detail.text_body.chars())
                .any(|c| ('\u{4E00}'..='\u{9FFF}').contains(&c)),
        };
        return match method {
            "ai.summarize" => {
                if is_cjk {
                    ok_serialized(
                        id,
                        plume_core::AiSummaryResult {
                            tldr: format!(
                                "摘要：《{}》：{}",
                                detail.summary.subject, detail.summary.snippet
                            ),
                            bullet_points: vec![
                                format!("发件人：{}", detail.summary.from.display_label()),
                                "在「设置 → AI 助手」配置 OpenAI 兼容接口即可启用实时大模型分析。"
                                    .to_owned(),
                            ],
                        },
                    )
                } else {
                    ok_serialized(
                        id,
                        plume_core::AiSummaryResult {
                            tldr: format!(
                                "Summary of \"{}\": {}",
                                detail.summary.subject, detail.summary.snippet
                            ),
                            bullet_points: vec![
                                format!("Sender: {}", detail.summary.from.display_label()),
                                "Configure your OpenAI-compatible API endpoint in Settings -> AI Assistant for live LLM analysis.".to_owned(),
                            ],
                        },
                    )
                }
            }
            "ai.translate" => {
                let target_lang = p.target_language.unwrap_or(settings.ai.target_language);
                let prefix = if target_lang.to_lowercase().starts_with("zh") {
                    "[译文]"
                } else {
                    "[Translated]"
                };
                ok_serialized(
                    id,
                    AiTranslateResult {
                        target_language: target_lang,
                        translated_subject: format!("{} {}", prefix, detail.summary.subject),
                        translated_body: detail.text_body.clone(),
                    },
                )
            }
            "ai.extract_todos" => {
                if is_cjk {
                    ok_serialized(
                        id,
                        vec![plume_core::AiTodoItem {
                            task: format!("审阅并回复《{}》", detail.summary.subject),
                            due_hint: Some("今天 16:00".to_owned()),
                        }],
                    )
                } else {
                    ok_serialized(
                        id,
                        vec![plume_core::AiTodoItem {
                            task: format!("Review & respond to \"{}\"", detail.summary.subject),
                            due_hint: Some("Today 16:00".to_owned()),
                        }],
                    )
                }
            }
            _ => {
                let instr_note = p
                    .instruction
                    .as_deref()
                    .map(str::trim)
                    .filter(|s| !s.is_empty());
                if is_cjk {
                    let body = if let Some(instr) = instr_note {
                        format!(
                            "你好，{}：\n\n感谢来信沟通《{}》。根据你的指示（{}），我这边已按此安排回复并跟进。\n\n祝好，",
                            detail.summary.from.display_label(),
                            detail.summary.subject,
                            instr
                        )
                    } else {
                        format!(
                            "你好，{}：\n\n感谢来信沟通《{}》。我这边已确认没有问题，按计划推进即可。\n\n祝好，",
                            detail.summary.from.display_label(),
                            detail.summary.subject
                        )
                    };
                    ok_serialized(
                        id,
                        AiDraftReplyResult {
                            subject: format!("Re: {}", detail.summary.subject),
                            body,
                        },
                    )
                } else {
                    let body = if let Some(instr) = instr_note {
                        format!(
                            "Hi {},\n\nThanks for reaching out regarding \"{}\". Following up as requested ({}).\n\nBest,",
                            detail.summary.from.display_label(),
                            detail.summary.subject,
                            instr
                        )
                    } else {
                        format!(
                            "Hi {},\n\nThanks for reaching out regarding \"{}\". Everything looks good on my end—let's proceed as planned.\n\nBest,",
                            detail.summary.from.display_label(),
                            detail.summary.subject
                        )
                    };
                    ok_serialized(
                        id,
                        AiDraftReplyResult {
                            subject: format!("Re: {}", detail.summary.subject),
                            body,
                        },
                    )
                }
            }
        };
    }

    RpcResponse::err(
        id,
        ERR_INVALID_PARAMS,
        "AI Assistant is disabled. Enable and configure an OpenAI-compatible endpoint in Settings -> AI.",
    )
}

pub(super) async fn handle_ai_classify_message(
    state: &Arc<DaemonState>,
    id: &str,
    params: Value,
) -> RpcResponse {
    let p: AiClassifyMessageParams = match parse_params(params) {
        Ok(v) => v,
        Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
    };
    let detail = match state
        .store
        .get_message_detail(p.message_id.clone(), false, true)
        .await
    {
        Ok(d) => d,
        Err(e) => return map_store_err(id, e),
    };
    let settings = state.store.get_settings().await.unwrap_or_default();
    let (effective_ai, _) = settings.ai.resolved_for_scenario(AiScenario::Triage);
    let output_lang = effective_ai.resolved_output_language(p.output_language.as_deref());
    let now = time::OffsetDateTime::now_utc().unix_timestamp();
    let effective_body = if detail.text_body.trim().is_empty() {
        detail.summary.snippet.as_str()
    } else {
        detail.text_body.as_str()
    };

    let (category, reason) = if settings.ai.enabled {
        let api_key = settings
            .ai
            .api_key_vault_id
            .as_deref()
            .and_then(|k| state.vault.get(k).ok());
        let fallback_key = resolve_fallback_api_key(state, &settings.ai);
        let client = match AiClient::for_scenario(&settings.ai, api_key, AiScenario::Triage) {
            Ok(c) => c.with_fallback_key(fallback_key),
            Err(e) => return RpcResponse::err(id, ERR_INTERNAL, e.to_string()),
        };
        match client
            .classify_message(
                &detail.summary.subject,
                detail.summary.from.display_label(),
                effective_body,
                output_lang.as_deref(),
            )
            .await
        {
            Ok(cls) => (cls.category, cls.reason),
            Err(e) => return RpcResponse::err(id, ERR_INTERNAL, e.to_string()),
        }
    } else if state.config.demo_mode {
        let own_addr = state
            .store
            .get_account_config(detail.summary.account_id.clone())
            .await
            .ok()
            .map(|c| c.email.address);
        let triage = plume_core::classify_message(&plume_core::TriageInput {
            has_otp: detail.summary.otp_code.is_some(),
            is_automated_header: false,
            has_list_unsubscribe: false,
            from_addr: &detail.summary.from.address,
            from_name: detail.summary.from.name.as_deref(),
            own_account_addr: own_addr.as_deref(),
            subject: &detail.summary.subject,
            text_body: effective_body,
            html_body: detail.html_body.as_deref(),
            in_reply_to: detail.in_reply_to.as_deref(),
            to_count: detail.summary.to.len(),
        });
        let is_cjk = is_cjk_output(
            output_lang.as_deref(),
            &detail.summary.subject,
            effective_body,
        );
        let demo_reason = match (triage.category, is_cjk) {
            (MailCategory::Promotions, true) => {
                "包含优惠活动、折扣促销或商业推广特征，归类为推广广告。"
            }
            (MailCategory::Promotions, false) => {
                "Detected promotional campaign, discount offer, or marketing outreach."
            }
            (MailCategory::Newsletters, true) => {
                "属于周期性订阅通讯、精选摘要或邮件列表内容，归类为订阅简报。"
            }
            (MailCategory::Newsletters, false) => {
                "Identified as a recurring editorial digest or subscribed newsletter."
            }
            (MailCategory::Updates, true) => {
                "属于自动化交易回执、账单通知或系统状态更新，归类为动态通知。"
            }
            (MailCategory::Updates, false) => {
                "Automated transactional receipt, account notice, or system update."
            }
            (MailCategory::Primary, true) => {
                "属于直接人工沟通或重要安全验证邮件，保留在聚焦收件箱。"
            }
            (MailCategory::Primary, false) => {
                "Direct human correspondence or important security notice kept in Focused."
            }
        };
        (triage.category, demo_reason.to_owned())
    } else {
        return RpcResponse::err(
            id,
            ERR_INVALID_PARAMS,
            "AI Assistant is disabled. Enable and configure an OpenAI-compatible endpoint in Settings -> AI.",
        );
    };

    match state
        .store
        .set_message_category(p.message_id, category, "ai".to_owned(), false, now)
        .await
    {
        Ok(summary) => {
            let _ = state.events_tx.send(DaemonEvent::MessageUpdated {
                message_id: summary.id.clone(),
                account_id: summary.account_id.clone(),
            });
            emit_counts(state).await;
            RpcResponse::ok(
                id,
                serde_json::to_value(AiClassifyMessageResult {
                    message: summary,
                    category,
                    reason,
                })
                .unwrap_or(Value::Null),
            )
        }
        Err(e) => map_store_err(id, e),
    }
}

pub(super) async fn handle_ai_digest_subscriptions(
    state: &Arc<DaemonState>,
    id: &str,
    params: Value,
) -> RpcResponse {
    let p: AiDigestSubscriptionsParams = match parse_params(params) {
        Ok(v) => v,
        Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
    };
    let now = time::OffsetDateTime::now_utc().unix_timestamp();

    let mut candidates = state
        .store
        .list_messages(ListMessagesQuery {
            smart_folder: Some(plume_core::SmartFolder::UnifiedInbox),
            account_id: None,
            folder: None,
            unread_only: true,
            sender: None,
            category_filter: Some("newsletters".to_owned()),
            label_id: None,
            limit: 8,
            offset: 0,
        })
        .await
        .unwrap_or_default();

    if candidates.len() < 8 {
        let remaining = 8 - candidates.len();
        let seen_ids: std::collections::HashSet<String> =
            candidates.iter().map(|m| m.id.0.clone()).collect();
        let promos = state
            .store
            .list_messages(ListMessagesQuery {
                smart_folder: Some(plume_core::SmartFolder::UnifiedInbox),
                account_id: None,
                folder: None,
                unread_only: true,
                sender: None,
                category_filter: Some("promotions".to_owned()),
                label_id: None,
                limit: remaining,
                offset: 0,
            })
            .await
            .unwrap_or_default();
        for msg in promos {
            if !seen_ids.contains(&msg.id.0) && candidates.len() < 8 {
                candidates.push(msg);
            }
        }
    }

    if candidates.is_empty() {
        return RpcResponse::ok(
            id,
            serde_json::to_value(AiDigestSubscriptionsResult {
                headline: String::new(),
                items: Vec::new(),
                generated_at_ts: now,
            })
            .unwrap_or(Value::Null),
        );
    }

    let settings = state.store.get_settings().await.unwrap_or_default();
    let (effective_ai, _) = settings.ai.resolved_for_scenario(AiScenario::Triage);
    let output_lang = effective_ai.resolved_output_language(p.output_language.as_deref());

    if settings.ai.enabled {
        let api_key = settings
            .ai
            .api_key_vault_id
            .as_deref()
            .and_then(|k| state.vault.get(k).ok());
        let fallback_key = resolve_fallback_api_key(state, &settings.ai);
        let client = match AiClient::for_scenario(&settings.ai, api_key, AiScenario::Triage) {
            Ok(c) => c.with_fallback_key(fallback_key),
            Err(e) => return RpcResponse::err(id, ERR_INTERNAL, e.to_string()),
        };

        let sender_labels: Vec<String> = candidates
            .iter()
            .map(|m| m.from.display_label().to_owned())
            .collect();
        let inputs: Vec<plume_ai::SubscriptionDigestInput<'_>> = candidates
            .iter()
            .zip(sender_labels.iter())
            .map(|(m, sender_name)| plume_ai::SubscriptionDigestInput {
                message_id: m.id.as_str(),
                sender_name: sender_name.as_str(),
                subject: m.subject.as_str(),
                snippet: m.snippet.as_str(),
            })
            .collect();

        return match client
            .digest_subscriptions(&inputs, output_lang.as_deref())
            .await
        {
            Ok(out) => {
                let items = out
                    .items
                    .into_iter()
                    .map(|item| AiSubscriptionDigestItem {
                        message_id: MessageId::new(item.message_id),
                        sender_name: item.sender_name,
                        subject: item.subject,
                        takeaway: item.takeaway,
                    })
                    .collect();
                RpcResponse::ok(
                    id,
                    serde_json::to_value(AiDigestSubscriptionsResult {
                        headline: out.headline,
                        items,
                        generated_at_ts: now,
                    })
                    .unwrap_or(Value::Null),
                )
            }
            Err(e) => RpcResponse::err(id, ERR_INTERNAL, e.to_string()),
        };
    }

    if state.config.demo_mode {
        let combined_subjects: String = candidates
            .iter()
            .map(|m| m.subject.as_str())
            .collect::<Vec<_>>()
            .join(" ");
        let combined_snippets: String = candidates
            .iter()
            .map(|m| m.snippet.as_str())
            .collect::<Vec<_>>()
            .join(" ");
        let is_cjk = is_cjk_output(
            output_lang.as_deref(),
            &combined_subjects,
            &combined_snippets,
        );
        let count = candidates.len();
        let headline = if is_cjk {
            format!("今日 {count} 封未读订阅与通讯核心速览")
        } else {
            format!("Editorial digest of {count} unread subscriptions")
        };
        let items = candidates
            .into_iter()
            .map(|m| {
                let sender_name = m.from.display_label().to_owned();
                let snippet_clean = m.snippet.trim();
                let takeaway = if !snippet_clean.is_empty() {
                    let truncated: String = snippet_clean.chars().take(120).collect();
                    if is_cjk {
                        format!("重点：{truncated}")
                    } else {
                        truncated
                    }
                } else if is_cjk {
                    format!("来自 {sender_name} 的最新一期《{}》。", m.subject)
                } else {
                    format!("Latest issue \"{}\" from {sender_name}.", m.subject)
                };
                AiSubscriptionDigestItem {
                    message_id: m.id,
                    sender_name,
                    subject: m.subject,
                    takeaway,
                }
            })
            .collect();
        return RpcResponse::ok(
            id,
            serde_json::to_value(AiDigestSubscriptionsResult {
                headline,
                items,
                generated_at_ts: now,
            })
            .unwrap_or(Value::Null),
        );
    }

    RpcResponse::err(
        id,
        ERR_INVALID_PARAMS,
        "AI Assistant is disabled. Enable and configure an OpenAI-compatible endpoint in Settings -> AI.",
    )
}
