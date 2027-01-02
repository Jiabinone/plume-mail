use super::accounts::{build_backend, resolve_account_secret};
use super::{emit_counts, resolve_move_target};
use crate::DaemonState;
use plume_ai::AiClient;
use plume_core::{FolderPath, MailBackend, MessageFlagsUpdate, MessageId, SpecialUse};
use plume_protocol::DaemonEvent;
use plume_store::UpsertMessageInput;
use std::sync::Arc;

pub async fn sync_folder_once(
    state: &Arc<DaemonState>,
    account_id: &plume_core::AccountId,
    folder: &FolderPath,
    special_use: SpecialUse,
    limit: usize,
) -> Result<usize, String> {
    let cfg = state
        .store
        .get_account_config(account_id.clone())
        .await
        .map_err(|e| e.to_string())?;
    let secret = resolve_account_secret(state, &cfg).await?;
    let backend = build_backend(&cfg, secret).map_err(|e| e.to_string())?;
    let count_res =
        sync_folder_with_backend(state, &*backend, account_id, folder, special_use, limit).await;
    backend.close().await;
    let count = count_res?;
    let _ = state.events_tx.send(DaemonEvent::SyncProgress {
        account_id: account_id.clone(),
        folder: folder.clone(),
        synced: count,
        folder_display_name: None,
        completed_folders: Some(1),
        total_folders: Some(1),
        phase: Some("folder_done".into()),
    });
    Ok(count)
}

pub(crate) async fn sync_folder_with_backend(
    state: &Arc<DaemonState>,
    backend: &dyn MailBackend,
    account_id: &plume_core::AccountId,
    folder: &FolderPath,
    special_use: SpecialUse,
    limit: usize,
) -> Result<usize, String> {
    let (_, highest_uid) = state
        .store
        .get_folder_sync_cursor(account_id.clone(), folder.clone())
        .await
        .unwrap_or((None, 0));
    let delta = backend
        .sync_folder(
            folder,
            if highest_uid > 0 {
                Some(highest_uid)
            } else {
                None
            },
            limit,
        )
        .await
        .map_err(|e| e.to_string())?;

    let is_inbox =
        special_use == SpecialUse::Inbox || folder.as_str().eq_ignore_ascii_case("inbox");
    let is_initial_sync = highest_uid == 0;
    let own_account_addr = state
        .store
        .get_account_config(account_id.clone())
        .await
        .ok()
        .map(|cfg| cfg.email.address);
    let account_folders = if is_inbox && !is_initial_sync {
        state
            .store
            .list_folders(Some(account_id.clone()))
            .await
            .unwrap_or_default()
    } else {
        Vec::new()
    };
    let ai_otp_config = if is_inbox && !is_initial_sync && !state.config.demo_mode {
        let settings = state.store.get_settings().await.unwrap_or_default();
        if settings.ai.enabled {
            let api_key = settings
                .ai
                .api_key_vault_id
                .as_deref()
                .and_then(|k| state.vault.get(k).ok());
            Some((settings.ai, api_key))
        } else {
            None
        }
    } else {
        None
    };
    let mut ai_otp_fallback_spawned = 0usize;
    let count = delta.messages.len();
    let mut new_inbox_summaries: Vec<plume_core::MessageSummary> = Vec::new();
    for m in delta.messages {
        let otp_outcome = if is_inbox {
            Some(plume_core::extract_verification_code_rich(
                &plume_core::OtpExtractionInput {
                    from_addr: &m.from.address,
                    from_name: m.from.name.as_deref(),
                    subject: &m.subject,
                    text_body: &m.text_body,
                    html_body: m.html_body.as_deref(),
                },
            ))
        } else {
            None
        };
        let otp = otp_outcome.as_ref().and_then(|o| o.extracted.clone());
        let needs_ai_otp_fallback = otp_outcome
            .as_ref()
            .is_some_and(|o| o.extracted.is_none() && o.needs_ai_fallback);
        let msg_id = MessageId::new(format!("{}:{}:{}", account_id, folder, m.uid.0));
        let existed_before = if is_inbox && !is_initial_sync {
            state
                .store
                .message_exists(msg_id.clone())
                .await
                .unwrap_or(false)
        } else {
            false
        };
        let thread_id = m
            .references
            .first()
            .cloned()
            .or_else(|| m.in_reply_to.clone())
            .or_else(|| m.message_id_header.clone())
            .unwrap_or_else(|| msg_id.0.clone());
        let thread_muted = state
            .store
            .is_thread_muted(thread_id.clone())
            .await
            .unwrap_or(false);
        let effective_is_read = m.is_read || thread_muted;
        let unsub_info = plume_core::parse_list_unsubscribe_headers(
            m.list_unsubscribe.as_deref(),
            m.list_unsubscribe_post.as_deref(),
        );
        let has_list_unsubscribe = unsub_info.https_url.is_some() || unsub_info.mailto.is_some();
        let needs_reply = plume_core::should_mark_needs_reply(&plume_core::NeedsReplyInput {
            is_inbox,
            is_read: effective_is_read,
            has_otp: otp.is_some(),
            is_automated_header: m.is_automated || has_list_unsubscribe,
            from_addr: &m.from.address,
            from_name: m.from.name.as_deref(),
            own_account_addr: own_account_addr.as_deref(),
            subject: &m.subject,
            text_body: &m.text_body,
            html_body: m.html_body.as_deref(),
            in_reply_to: m.in_reply_to.as_deref(),
            to_count: m.to.len(),
        });
        let otp_code = otp.as_ref().map(|o| o.code.clone());
        let otp_service = otp.as_ref().and_then(|o| o.service.clone());
        let is_starred = m.is_starred || special_use == SpecialUse::Flagged;
        let is_draft = m.is_draft || special_use == SpecialUse::Drafts;
        let has_attachments = !m.attachments.is_empty();

        let mut candidate_summary =
            if is_inbox && !is_initial_sync && !effective_is_read && !existed_before {
                let triage = plume_core::classify_message(&plume_core::TriageInput {
                    has_otp: otp_code.is_some(),
                    is_automated_header: m.is_automated || has_list_unsubscribe,
                    has_list_unsubscribe,
                    from_addr: &m.from.address,
                    from_name: m.from.name.as_deref(),
                    own_account_addr: own_account_addr.as_deref(),
                    subject: &m.subject,
                    text_body: &m.text_body,
                    html_body: m.html_body.as_deref(),
                    in_reply_to: m.in_reply_to.as_deref(),
                    to_count: m.to.len(),
                });
                Some(plume_core::MessageSummary {
                    id: msg_id.clone(),
                    account_id: account_id.clone(),
                    folder_path: folder.clone(),
                    uid: m.uid,
                    message_id_header: m.message_id_header.clone(),
                    thread_id: thread_id.clone(),
                    subject: m.subject.clone(),
                    from: m.from.clone(),
                    to: m.to.clone(),
                    date_ts: m.date_ts,
                    snippet: m.snippet.clone(),
                    is_read: effective_is_read,
                    is_starred,
                    is_draft,
                    has_attachments,
                    needs_reply,
                    snooze_until_ts: None,
                    follow_up_at_ts: None,
                    otp_code: otp_code.clone(),
                    otp_service: otp_service.clone(),
                    category: triage.category,
                    category_source: "rule".to_owned(),
                    unsubscribe_url: unsub_info.https_url.clone(),
                    unsubscribe_mailto: unsub_info.mailto.clone(),
                    unsubscribe_one_click: unsub_info.one_click,
                    is_vip: false,
                    is_pinned: false,
                    is_muted: thread_muted,
                    labels: Vec::new(),
                })
            } else {
                None
            };

        let thread_id_for_followup = thread_id.clone();
        let in_reply_to_for_followup = m.in_reply_to.clone();
        let references_for_followup = m.references.clone();
        let from_addr_for_followup = m.from.address.clone();
        let date_ts_for_followup = m.date_ts;
        let ooo_payload = (is_inbox
            && !is_initial_sync
            && !existed_before
            && !is_draft
            && !effective_is_read
            && !thread_muted
            && !state.config.demo_mode
            && otp_code.is_none())
        .then(|| {
            (
                m.message_id_header.clone(),
                m.subject.clone(),
                m.is_automated || has_list_unsubscribe,
                unsub_info.https_url.clone(),
                unsub_info.mailto.clone(),
            )
        });
        let remote_labels = m.remote_labels;
        let ai_otp_payload = if is_inbox
            && !is_initial_sync
            && !existed_before
            && !is_draft
            && needs_ai_otp_fallback
            && ai_otp_fallback_spawned < 3
            && let Some((ai_cfg, api_key)) = ai_otp_config.clone()
        {
            Some((
                ai_cfg,
                api_key,
                m.from.clone(),
                m.subject.clone(),
                m.text_body.clone(),
                m.html_body.clone(),
                m.date_ts,
            ))
        } else {
            None
        };

        let input = UpsertMessageInput {
            id: msg_id.clone(),
            account_id: account_id.clone(),
            folder_path: folder.clone(),
            uid: m.uid,
            message_id_header: m.message_id_header,
            thread_id,
            in_reply_to: m.in_reply_to,
            references: m.references,
            subject: m.subject.clone(),
            from_name: m.from.name.clone(),
            from_addr: m.from.address.clone(),
            to: m.to,
            cc: m.cc,
            date_ts: m.date_ts,
            snippet: m.snippet,
            text_body: m.text_body,
            html_body: m.html_body,
            attachments: m.attachments,
            is_read: effective_is_read,
            is_starred,
            is_draft,
            needs_reply,
            snooze_until_ts: None,
            follow_up_at_ts: None,
            otp_code: otp_code.clone(),
            otp_service: otp_service.clone(),
            is_automated: m.is_automated || has_list_unsubscribe,
            list_unsubscribe_url: unsub_info.https_url,
            list_unsubscribe_mailto: unsub_info.mailto,
            list_unsubscribe_post: unsub_info.one_click,
            authentication_results: m.authentication_results,
            reply_to: m.reply_to,
            raw_size: m.raw_size,
        };
        let upsert_ok = state.store.upsert_message(input).await.is_ok();
        if upsert_ok && !remote_labels.is_empty() {
            let label_now_ts = time::OffsetDateTime::now_utc().unix_timestamp();
            let mut remote_label_ids = Vec::with_capacity(remote_labels.len());
            for name in remote_labels {
                match state
                    .store
                    .ensure_label_by_name(name.clone(), label_now_ts)
                    .await
                {
                    Ok(label) => {
                        if !remote_label_ids.contains(&label.id) {
                            remote_label_ids.push(label.id);
                        }
                    }
                    Err(err) => {
                        tracing::warn!(
                            account = %account_id,
                            message_id = %msg_id,
                            label = %name,
                            error = %err,
                            "skipping invalid remote label during sync"
                        );
                    }
                }
            }
            if !remote_label_ids.is_empty()
                && let Err(err) = state
                    .store
                    .batch_set_message_labels(
                        vec![msg_id.clone()],
                        remote_label_ids,
                        Vec::new(),
                        label_now_ts,
                    )
                    .await
            {
                tracing::warn!(
                    account = %account_id,
                    message_id = %msg_id,
                    error = %err,
                    "failed to merge remote labels onto synced message"
                );
            }
        }

        if thread_muted && !m.is_read && !state.config.demo_mode {
            let flags = MessageFlagsUpdate {
                read: Some(true),
                starred: None,
                needs_reply: None,
                pinned: None,
            };
            if let Err(err) = backend.set_flags(folder, m.uid, flags).await {
                tracing::warn!(
                    account = %account_id,
                    message_id = %msg_id,
                    error = %err,
                    "best-effort remote mark-read for muted thread failed"
                );
            }
        }

        let mut suppress_new_message = thread_muted;
        if is_inbox && !is_initial_sync && !existed_before && !is_draft {
            let now_ts = time::OffsetDateTime::now_utc().unix_timestamp();
            match state
                .store
                .apply_enabled_rules_to_message(msg_id.clone(), now_ts)
                .await
            {
                Ok(res) if !res.matched_rule_ids.is_empty() => {
                    if !state.config.demo_mode {
                        if res.marked_read || res.starred {
                            let flags = MessageFlagsUpdate {
                                read: res.marked_read.then_some(true),
                                starred: res.starred.then_some(true),
                                needs_reply: None,
                                pinned: None,
                            };
                            if let Err(err) = backend.set_flags(folder, m.uid, flags).await {
                                tracing::warn!(
                                    account = %account_id,
                                    message_id = %msg_id,
                                    error = %err,
                                    "best-effort remote flag update for incoming rule failed"
                                );
                            }
                        }
                        if let Some(dest) = &res.target_folder {
                            let resolved_dest = resolve_move_target(&account_folders, dest);
                            if resolved_dest != *folder
                                && let Err(err) =
                                    backend.move_message(folder, &resolved_dest, m.uid).await
                            {
                                tracing::warn!(
                                    account = %account_id,
                                    message_id = %msg_id,
                                    dest = %resolved_dest,
                                    error = %err,
                                    "best-effort remote move for incoming rule failed"
                                );
                            }
                        }
                    }

                    let _ = state.events_tx.send(DaemonEvent::MessageUpdated {
                        message_id: msg_id.clone(),
                        account_id: account_id.clone(),
                    });

                    if res.marked_read || res.archived_or_moved {
                        suppress_new_message = true;
                    } else if let Some(ref mut summary) = candidate_summary {
                        if res.starred {
                            summary.is_starred = true;
                        }
                        if let Some(cat) = res.category_changed {
                            summary.category = cat;
                            summary.category_source = "user_rule".to_owned();
                        }
                        if let Some(nr) = res.needs_reply_changed {
                            summary.needs_reply = nr;
                        }
                    }
                }
                Ok(_) => {}
                Err(err) => {
                    tracing::warn!(
                        account = %account_id,
                        message_id = %msg_id,
                        error = %err,
                        "failed to evaluate mail rules on incoming message"
                    );
                }
            }
        }

        if !suppress_new_message && let Some(summary) = candidate_summary {
            new_inbox_summaries.push(summary);
        }

        if upsert_ok
            && !suppress_new_message
            && let Some((mid, subj, auto, unsub_url, unsub_mailto)) = ooo_payload
            && let Some(acct_email) = own_account_addr.as_deref()
        {
            let input = super::ooo_dispatch::OooDispatchInput {
                account_id,
                account_email: acct_email,
                msg_id: &msg_id,
                sender_addr: &from_addr_for_followup,
                subject: &subj,
                message_id_header: mid.as_deref(),
                references: &references_for_followup,
                is_automated: auto,
                list_unsubscribe_url: unsub_url.as_deref(),
                list_unsubscribe_mailto: unsub_mailto.as_deref(),
            };
            super::ooo_dispatch::maybe_dispatch_ooo_reply(state, input).await;
        }

        if is_inbox
            && let Ok(cleared_followups) = state
                .store
                .clear_follow_up_on_incoming_reply(
                    account_id.clone(),
                    thread_id_for_followup,
                    in_reply_to_for_followup,
                    references_for_followup,
                    from_addr_for_followup,
                    own_account_addr.clone(),
                    date_ts_for_followup,
                )
                .await
        {
            for cleared_id in cleared_followups {
                let _ = state.events_tx.send(DaemonEvent::MessageUpdated {
                    message_id: cleared_id,
                    account_id: account_id.clone(),
                });
            }
        }

        if let Some(code) = otp_code {
            let _ = state.events_tx.send(DaemonEvent::VerificationCodeDetected {
                record: plume_core::OtpRecord {
                    message_id: msg_id,
                    account_id: account_id.clone(),
                    code,
                    service: otp_service,
                    from: m.from,
                    subject: m.subject,
                    date_ts: m.date_ts,
                },
            });
        } else if let Some((
            ai_cfg,
            api_key,
            from_for_ai,
            subject_for_ai,
            text_body_for_ai,
            html_body_for_ai,
            date_ts_for_ai,
        )) = ai_otp_payload
        {
            ai_otp_fallback_spawned += 1;
            let st = Arc::clone(state);
            let msg_id_for_ai = msg_id.clone();
            let account_id_for_ai = account_id.clone();
            tokio::spawn(async move {
                let Ok(client) =
                    AiClient::for_scenario(&ai_cfg, api_key, plume_core::AiScenario::Triage)
                else {
                    return;
                };
                let plain_for_ai = plume_core::extract_plain_text_for_otp(
                    &text_body_for_ai,
                    html_body_for_ai.as_deref(),
                );
                let from_label = match from_for_ai.name.as_deref().map(str::trim) {
                    Some(name) if !name.is_empty() => {
                        format!("{name} <{}>", from_for_ai.address)
                    }
                    _ => from_for_ai.address.clone(),
                };
                let ai_res = match tokio::time::timeout(
                    std::time::Duration::from_secs(15),
                    client.extract_otp(&from_label, &subject_for_ai, &plain_for_ai),
                )
                .await
                {
                    Ok(Ok(res)) => res,
                    Ok(Err(err)) => {
                        tracing::debug!(
                            message_id = %msg_id_for_ai,
                            error = %err,
                            "gray-zone AI OTP fallback failed"
                        );
                        return;
                    }
                    Err(_) => {
                        tracing::debug!(
                            message_id = %msg_id_for_ai,
                            "gray-zone AI OTP fallback timed out"
                        );
                        return;
                    }
                };
                if !ai_res.is_otp {
                    return;
                }
                let Some(raw_code) = ai_res.code.as_deref() else {
                    return;
                };
                let input_for_verify = plume_core::OtpExtractionInput {
                    from_addr: &from_for_ai.address,
                    from_name: from_for_ai.name.as_deref(),
                    subject: &subject_for_ai,
                    text_body: &text_body_for_ai,
                    html_body: html_body_for_ai.as_deref(),
                };
                let Some(validated_code) =
                    plume_core::validate_ai_extracted_otp(raw_code, &input_for_verify)
                else {
                    tracing::debug!(
                        message_id = %msg_id_for_ai,
                        raw_code = %raw_code,
                        "rejected unverified AI-extracted OTP code"
                    );
                    return;
                };
                let service = ai_res.service.or_else(|| {
                    from_for_ai
                        .name
                        .as_deref()
                        .map(str::trim)
                        .filter(|s| !s.is_empty())
                        .map(ToOwned::to_owned)
                });
                match st
                    .store
                    .update_message_otp(
                        msg_id_for_ai.clone(),
                        validated_code.clone(),
                        service.clone(),
                    )
                    .await
                {
                    Ok(true) => {
                        let _ = st.events_tx.send(DaemonEvent::VerificationCodeDetected {
                            record: plume_core::OtpRecord {
                                message_id: msg_id_for_ai.clone(),
                                account_id: account_id_for_ai.clone(),
                                code: validated_code,
                                service,
                                from: from_for_ai,
                                subject: subject_for_ai,
                                date_ts: date_ts_for_ai,
                            },
                        });
                        let _ = st.events_tx.send(DaemonEvent::MessageUpdated {
                            message_id: msg_id_for_ai,
                            account_id: account_id_for_ai,
                        });
                        emit_counts(&st).await;
                    }
                    Ok(false) => {}
                    Err(err) => {
                        tracing::warn!(
                            message_id = %msg_id_for_ai,
                            error = %err,
                            "failed to persist AI-extracted OTP"
                        );
                    }
                }
            });
        }
    }

    // Always persist cursor (even for empty folders where highest_uid == 0) so on-demand sync doesn't re-run on every click
    let persisted_uid_validity = delta.uid_validity.or(Some(0));
    let persisted_hi = delta.highest_uid.unwrap_or(highest_uid);
    let _ = state
        .store
        .update_folder_sync_cursor(
            account_id.clone(),
            folder.clone(),
            persisted_uid_validity,
            persisted_hi,
        )
        .await;

    if !new_inbox_summaries.is_empty() {
        new_inbox_summaries.sort_by_key(|a| std::cmp::Reverse(a.date_ts));
        for summary in new_inbox_summaries.into_iter().take(5) {
            let _ = state.events_tx.send(DaemonEvent::NewMessage {
                message: Box::new(summary),
            });
        }
    }

    Ok(count)
}
