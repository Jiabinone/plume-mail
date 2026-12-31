use super::{emit_counts, map_store_err, parse_params};
use crate::DaemonState;
use plume_core::MessageId;
use plume_protocol::{
    DaemonEvent, ERR_INTERNAL, ERR_INVALID_PARAMS, RpcResponse, SubscriptionArchiveSenderParams,
    SubscriptionArchiveSenderResult, SubscriptionUnsubscribeParams, SubscriptionUnsubscribeResult,
};
use serde_json::Value;
use std::sync::Arc;

pub(super) async fn handle_subscriptions_list(state: &Arc<DaemonState>, id: String) -> RpcResponse {
    let now = time::OffsetDateTime::now_utc().unix_timestamp();
    match state.store.list_subscriptions(now).await {
        Ok(list) => RpcResponse::ok(id, serde_json::to_value(list).unwrap_or(Value::Null)),
        Err(e) => map_store_err(&id, e),
    }
}

pub(super) const RFC8058_DNS_TIMEOUT: std::time::Duration = std::time::Duration::from_secs(5);
pub(super) const RFC8058_CONNECT_TIMEOUT: std::time::Duration = std::time::Duration::from_secs(5);
const RFC8058_REQUEST_TIMEOUT: std::time::Duration = std::time::Duration::from_secs(10);
pub(super) const RFC8058_ERROR_BODY_MAX_BYTES: usize = 4096;

fn decode_bounded_error_utf8(bytes: &[u8], was_truncated: bool) -> String {
    let slice = if was_truncated {
        // Back off across any incomplete trailing UTF-8 codepoint split at the byte cap.
        let mut end = bytes.len();
        let min_start = end.saturating_sub(4);
        while end > min_start && (bytes[end - 1] & 0b1100_0000) == 0b1000_0000 {
            end -= 1;
        }
        if end > min_start {
            let lead = bytes[end - 1];
            let expected_len = if lead & 0b1110_0000 == 0b1100_0000 {
                Some(2)
            } else if lead & 0b1111_0000 == 0b1110_0000 {
                Some(3)
            } else if lead & 0b1111_1000 == 0b1111_0000 {
                Some(4)
            } else {
                None
            };
            if let Some(len) = expected_len
                && bytes.len() - (end - 1) < len
            {
                end -= 1;
            } else {
                end = bytes.len();
            }
        }
        &bytes[..end]
    } else {
        bytes
    };
    String::from_utf8_lossy(slice).trim().to_owned()
}

async fn read_bounded_error_body(mut resp: reqwest::Response, max_bytes: usize) -> String {
    let mut buf = Vec::with_capacity(max_bytes.min(1024));
    let mut truncated = false;
    while let Ok(Some(chunk)) = resp.chunk().await {
        let remaining = max_bytes.saturating_sub(buf.len());
        if remaining == 0 {
            truncated = true;
            break;
        }
        if chunk.len() > remaining {
            buf.extend_from_slice(&chunk[..remaining]);
            truncated = true;
            break;
        }
        buf.extend_from_slice(&chunk);
        if buf.len() >= max_bytes {
            truncated = true;
            break;
        }
    }
    decode_bounded_error_utf8(&buf, truncated)
}

pub(super) fn build_rfc8058_client_builder() -> reqwest::ClientBuilder {
    reqwest::Client::builder()
        .no_proxy()
        .redirect(reqwest::redirect::Policy::none())
        .connect_timeout(RFC8058_CONNECT_TIMEOUT)
        .timeout(RFC8058_REQUEST_TIMEOUT)
        .user_agent("Plume-Mail/0.1")
}

pub(super) async fn resolve_unsubscribe_addrs_with_timeout<F, I>(
    domain: &str,
    timeout: std::time::Duration,
    lookup: F,
) -> Result<Vec<std::net::SocketAddr>, String>
where
    F: std::future::Future<Output = std::io::Result<I>>,
    I: Iterator<Item = std::net::SocketAddr>,
{
    let resolved: Vec<std::net::SocketAddr> = tokio::time::timeout(timeout, lookup)
        .await
        .map_err(|_| format!("DNS resolution timed out for unsubscribe host '{domain}'"))?
        .map_err(|e| format!("DNS resolution failed for unsubscribe host '{domain}': {e}"))?
        .collect();
    if resolved.is_empty() {
        return Err(format!(
            "unsubscribe host '{domain}' resolved to no addresses"
        ));
    }
    for addr in &resolved {
        if plume_core::unsubscribe::is_disallowed_ip(addr.ip()) {
            return Err(format!(
                "blocked unsubscribe host '{domain}' resolving to disallowed IP {}",
                addr.ip()
            ));
        }
    }
    Ok(resolved)
}

pub(crate) async fn execute_rfc8058_post(
    url: &str,
    client: &reqwest::Client,
) -> Result<(), String> {
    let resp = client
        .post(url)
        .header(
            reqwest::header::CONTENT_TYPE,
            "application/x-www-form-urlencoded",
        )
        .body("List-Unsubscribe=One-Click")
        .send()
        .await
        .map_err(|e| format!("one-click unsubscribe POST failed: {e}"))?;
    let status = resp.status();
    if !status.is_success() {
        let body_snippet = read_bounded_error_body(resp, RFC8058_ERROR_BODY_MAX_BYTES).await;
        if body_snippet.is_empty() {
            return Err(format!(
                "one-click unsubscribe endpoint returned HTTP {status}"
            ));
        }
        return Err(format!(
            "one-click unsubscribe endpoint returned HTTP {status}: {body_snippet}"
        ));
    }
    Ok(())
}

async fn perform_ssrf_safe_rfc8058_post(raw_url: &str) -> Result<String, String> {
    let validated = plume_core::unsubscribe::validate_public_https_url(raw_url)?;
    let parsed =
        url::Url::parse(&validated).map_err(|e| format!("invalid unsubscribe URL: {e}"))?;
    let port = parsed.port_or_known_default().unwrap_or(443);

    let mut builder = build_rfc8058_client_builder();

    match parsed.host() {
        Some(url::Host::Ipv4(v4)) => {
            let ip = std::net::IpAddr::V4(v4);
            if plume_core::unsubscribe::is_disallowed_ip(ip) {
                return Err(format!("blocked unsubscribe literal IPv4 {ip}"));
            }
        }
        Some(url::Host::Ipv6(v6)) => {
            let ip = std::net::IpAddr::V6(v6);
            if plume_core::unsubscribe::is_disallowed_ip(ip) {
                return Err(format!("blocked unsubscribe literal IPv6 {ip}"));
            }
        }
        Some(url::Host::Domain(domain)) => {
            let resolved = resolve_unsubscribe_addrs_with_timeout(
                domain,
                RFC8058_DNS_TIMEOUT,
                tokio::net::lookup_host((domain, port)),
            )
            .await?;
            builder = builder.resolve(domain, resolved[0]);
        }
        None => return Err("unsubscribe URL missing host".to_owned()),
    }

    let client = builder
        .build()
        .map_err(|e| format!("failed to build unsubscribe HTTP client: {e}"))?;

    execute_rfc8058_post(&validated, &client).await?;
    Ok(validated)
}

pub(super) async fn handle_subscriptions_unsubscribe(
    state: &Arc<DaemonState>,
    id: &str,
    params: Value,
) -> RpcResponse {
    let p: SubscriptionUnsubscribeParams = match parse_params(params) {
        Ok(v) => v,
        Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
    };
    let sender_addr = p.sender_addr.trim().to_ascii_lowercase();
    if sender_addr.is_empty() {
        return RpcResponse::err(id, ERR_INVALID_PARAMS, "sender_addr must not be empty");
    }

    let now = time::OffsetDateTime::now_utc().unix_timestamp();

    let mut unsub_url: Option<String> = None;
    let mut unsub_mailto: Option<String> = None;
    let mut one_click = false;
    let mut requested_msg_account: Option<(MessageId, plume_core::AccountId)> = None;

    if let Some(mid) = p.message_id.clone()
        && let Ok(summary) = state.store.get_message_summary(mid).await
        && summary
            .from
            .address
            .trim()
            .eq_ignore_ascii_case(&sender_addr)
    {
        requested_msg_account = Some((summary.id.clone(), summary.account_id.clone()));
        unsub_url = summary.unsubscribe_url;
        unsub_mailto = summary.unsubscribe_mailto;
        one_click = summary.unsubscribe_one_click;
    }

    if unsub_url.is_none()
        && unsub_mailto.is_none()
        && let Ok(subs) = state.store.list_subscriptions(now).await
        && let Some(sub) = subs
            .into_iter()
            .find(|s| s.sender_addr.eq_ignore_ascii_case(&sender_addr))
    {
        unsub_url = sub.unsubscribe_url;
        unsub_mailto = sub.unsubscribe_mailto;
        one_click = sub.unsubscribe_one_click;
    }

    let (status, target_url, target_mailto) =
        if one_click && let Some(raw_url) = unsub_url.as_deref() {
            let validated = match plume_core::unsubscribe::validate_public_https_url(raw_url) {
                Ok(v) => v,
                Err(e) => {
                    return RpcResponse::err(
                        id,
                        ERR_INVALID_PARAMS,
                        format!("blocked unsafe unsubscribe URL: {e}"),
                    );
                }
            };
            if !state.config.demo_mode
                && let Err(e) = perform_ssrf_safe_rfc8058_post(&validated).await
            {
                return RpcResponse::err(id, ERR_INTERNAL, e);
            }
            ("unsubscribed_one_click".to_owned(), Some(validated), None)
        } else if let Some(raw_url) = unsub_url.as_deref()
            && let Ok(validated) = plume_core::unsubscribe::validate_public_https_url(raw_url)
        {
            ("open_url".to_owned(), Some(validated), None)
        } else if let Some(mailto) = unsub_mailto
            .as_deref()
            .map(str::trim)
            .filter(|s| !s.is_empty())
        {
            ("open_mailto".to_owned(), None, Some(mailto.to_owned()))
        } else {
            ("muted_locally".to_owned(), None, None)
        };

    let also_route_promotions = status == "muted_locally";
    if let Err(e) = state
        .store
        .mark_sender_unsubscribed(sender_addr.clone(), now, also_route_promotions)
        .await
    {
        return map_store_err(id, e);
    }

    let mut emitted_update = false;
    let mut archived_count = 0u64;
    if p.archive_existing {
        match state
            .store
            .archive_sender_messages(sender_addr.clone())
            .await
        {
            Ok(archived) => {
                archived_count = archived.len() as u64;
                if let Some((mid, aid)) = archived.into_iter().next() {
                    emitted_update = true;
                    let _ = state.events_tx.send(DaemonEvent::MessageUpdated {
                        message_id: mid,
                        account_id: aid,
                    });
                }
            }
            Err(e) => return map_store_err(id, e),
        }
    }

    if !emitted_update && let Some((mid, aid)) = requested_msg_account {
        let _ = state.events_tx.send(DaemonEvent::MessageUpdated {
            message_id: mid,
            account_id: aid,
        });
    }
    emit_counts(state).await;

    RpcResponse::ok(
        id,
        serde_json::to_value(SubscriptionUnsubscribeResult {
            status,
            sender_addr,
            target_url,
            target_mailto,
            archived_count,
            unsubscribed_at_ts: now,
        })
        .unwrap_or(Value::Null),
    )
}

pub(super) async fn handle_subscriptions_archive_sender(
    state: &Arc<DaemonState>,
    id: &str,
    params: Value,
) -> RpcResponse {
    let p: SubscriptionArchiveSenderParams = match parse_params(params) {
        Ok(v) => v,
        Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
    };
    let sender_addr = p.sender_addr.trim().to_ascii_lowercase();
    if sender_addr.is_empty() {
        return RpcResponse::err(id, ERR_INVALID_PARAMS, "sender_addr must not be empty");
    }

    match state
        .store
        .archive_sender_messages(sender_addr.clone())
        .await
    {
        Ok(archived) => {
            let archived_count = archived.len() as u64;
            if let Some((mid, aid)) = archived.into_iter().next() {
                let _ = state.events_tx.send(DaemonEvent::MessageUpdated {
                    message_id: mid,
                    account_id: aid,
                });
            }
            emit_counts(state).await;
            RpcResponse::ok(
                id,
                serde_json::to_value(SubscriptionArchiveSenderResult {
                    sender_addr,
                    archived_count,
                })
                .unwrap_or(Value::Null),
            )
        }
        Err(e) => map_store_err(id, e),
    }
}
