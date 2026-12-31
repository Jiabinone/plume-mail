use super::{ok_serialized, parse_params};
use crate::{DaemonState, OAuthSessionEntry};
use plume_core::SecretValue;
use plume_protocol::{
    ERR_INTERNAL, ERR_INVALID_PARAMS, ERR_NOT_FOUND, OAuthSessionParams, OAuthSessionStatus,
    OAuthStartParams, OAuthStartResult, RpcResponse,
};
use serde_json::{Value, json};
use std::sync::Arc;

pub(super) async fn dispatch(
    state: &Arc<DaemonState>,
    id: String,
    method: &str,
    params: Value,
) -> RpcResponse {
    match method {
        "oauth.start" => {
            let p: OAuthStartParams = match parse_params(params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            let provider = match plume_oauth::OAuthProviderConfig::by_name(&p.provider) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e.to_string()),
            };
            let client_id = p.client_id.trim().to_owned();
            if client_id.is_empty() {
                return RpcResponse::err(id, ERR_INVALID_PARAMS, "client_id must not be empty");
            }

            let client_secret_opt = p
                .client_secret
                .map(|s| s.trim().to_owned())
                .filter(|s| !s.is_empty());
            if let Some(ref cs) = client_secret_opt {
                let vault_key = format!("oauth_secret:{}", p.account_id);
                let _ = state.vault.set(&vault_key, &SecretValue::new(cs.clone()));
            }

            let session_id = uuid::Uuid::new_v4().to_string();
            let tokens_dir = state.config.home_dir.join("tokens");
            let _ = std::fs::create_dir_all(&tokens_dir);
            let safe_acct: String = p
                .account_id
                .as_str()
                .chars()
                .map(|c| {
                    if c.is_ascii_alphanumeric() || c == '-' || c == '_' {
                        c
                    } else {
                        '_'
                    }
                })
                .collect();
            let token_path = tokens_dir.join(format!("{safe_acct}.json"));
            let proxy_opt = p.proxy.filter(|s| !s.trim().is_empty());

            if p.flow.as_deref() == Some("device_code") {
                let challenge = match plume_oauth::start_device_code(
                    &provider,
                    &client_id,
                    proxy_opt.as_deref(),
                )
                .await
                {
                    Ok(c) => c,
                    Err(e) => return RpcResponse::err(id, ERR_INTERNAL, e.to_string()),
                };

                let st_bg = Arc::clone(state);
                let sid_bg = session_id.clone();
                let device_code_bg = challenge.device_code.clone();
                let interval_bg = challenge.interval;
                let expires_bg = challenge.expires_in;
                let join_handle = tokio::spawn(async move {
                    let result = async {
                        let token_set = plume_oauth::poll_device_code_token(
                            &provider,
                            &client_id,
                            &device_code_bg,
                            interval_bg,
                            expires_bg,
                            proxy_opt.as_deref(),
                        )
                        .await?;
                        token_set.save(&token_path)?;
                        Ok::<_, plume_core::CoreError>((token_path, token_set.expires_at_ts))
                    }
                    .await;

                    let mut sessions = st_bg.oauth_sessions.lock().await;
                    if let Some(entry) = sessions.get_mut(&sid_bg) {
                        if entry.status.status == "canceled" {
                            return;
                        }
                        entry.abort_handle = None;
                        match result {
                            Ok((path, exp)) => {
                                entry.status = OAuthSessionStatus {
                                    status: "completed".to_owned(),
                                    token_file: Some(path.display().to_string()),
                                    expires_at_ts: Some(exp),
                                    error: None,
                                };
                            }
                            Err(err) => {
                                entry.status = OAuthSessionStatus {
                                    status: "failed".to_owned(),
                                    token_file: None,
                                    expires_at_ts: None,
                                    error: Some(err.to_string()),
                                };
                            }
                        }
                    }
                });

                {
                    let mut sessions = state.oauth_sessions.lock().await;
                    sessions.insert(
                        session_id.clone(),
                        OAuthSessionEntry {
                            status: OAuthSessionStatus {
                                status: "pending".to_owned(),
                                token_file: None,
                                expires_at_ts: None,
                                error: None,
                            },
                            abort_handle: Some(join_handle.abort_handle()),
                        },
                    );
                }

                return ok_serialized(
                    id,
                    OAuthStartResult {
                        session_id,
                        authorize_url: challenge.verification_uri.clone(),
                        redirect_uri: String::new(),
                        user_code: Some(challenge.user_code),
                        verification_uri: Some(challenge.verification_uri),
                        expires_in: Some(challenge.expires_in),
                    },
                );
            }

            let (listener, port) = match plume_oauth::bind_loopback_listener(p.redirect_port).await
            {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INTERNAL, e.to_string()),
            };
            let redirect_uri = format!("http://127.0.0.1:{port}/callback");
            let pkce = plume_oauth::generate_pkce();
            let authorize_url = match plume_oauth::build_authorize_url_with_hint(
                &provider,
                &client_id,
                &redirect_uri,
                &pkce,
                p.email.as_deref(),
            ) {
                Ok(u) => u,
                Err(e) => return RpcResponse::err(id, ERR_INTERNAL, e.to_string()),
            };

            let st_bg = Arc::clone(state);
            let sid_bg = session_id.clone();
            let redirect_bg = redirect_uri.clone();
            let join_handle = tokio::spawn(async move {
                let result = async {
                    let code = plume_oauth::accept_loopback_code(
                        listener,
                        &pkce.state,
                        std::time::Duration::from_secs(180),
                    )
                    .await?;
                    let token_set = plume_oauth::exchange_code(
                        &provider,
                        &client_id,
                        client_secret_opt.as_deref(),
                        &redirect_bg,
                        &code,
                        &pkce.verifier,
                        proxy_opt.as_deref(),
                    )
                    .await?;
                    token_set.save(&token_path)?;
                    Ok::<_, plume_core::CoreError>((token_path, token_set.expires_at_ts))
                }
                .await;

                let mut sessions = st_bg.oauth_sessions.lock().await;
                if let Some(entry) = sessions.get_mut(&sid_bg) {
                    if entry.status.status == "canceled" {
                        return;
                    }
                    entry.abort_handle = None;
                    match result {
                        Ok((path, exp)) => {
                            entry.status = OAuthSessionStatus {
                                status: "completed".to_owned(),
                                token_file: Some(path.display().to_string()),
                                expires_at_ts: Some(exp),
                                error: None,
                            };
                        }
                        Err(err) => {
                            entry.status = OAuthSessionStatus {
                                status: "failed".to_owned(),
                                token_file: None,
                                expires_at_ts: None,
                                error: Some(err.to_string()),
                            };
                        }
                    }
                }
            });

            {
                let mut sessions = state.oauth_sessions.lock().await;
                sessions.insert(
                    session_id.clone(),
                    OAuthSessionEntry {
                        status: OAuthSessionStatus {
                            status: "pending".to_owned(),
                            token_file: None,
                            expires_at_ts: None,
                            error: None,
                        },
                        abort_handle: Some(join_handle.abort_handle()),
                    },
                );
            }

            ok_serialized(
                id,
                OAuthStartResult {
                    session_id,
                    authorize_url,
                    redirect_uri,
                    user_code: None,
                    verification_uri: None,
                    expires_in: None,
                },
            )
        }
        "oauth.status" => {
            let p: OAuthSessionParams = match parse_params(params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            let sessions = state.oauth_sessions.lock().await;
            match sessions.get(&p.session_id) {
                Some(entry) => RpcResponse::ok(
                    id,
                    serde_json::to_value(&entry.status).unwrap_or(Value::Null),
                ),
                None => RpcResponse::err(id, ERR_NOT_FOUND, "oauth session not found"),
            }
        }
        "oauth.cancel" => {
            let p: OAuthSessionParams = match parse_params(params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            let mut sessions = state.oauth_sessions.lock().await;
            if let Some(entry) = sessions.get_mut(&p.session_id) {
                if let Some(handle) = entry.abort_handle.take() {
                    handle.abort();
                }
                entry.status.status = "canceled".to_owned();
                RpcResponse::ok(id, json!({ "canceled": true }))
            } else {
                RpcResponse::ok(id, json!({ "canceled": false }))
            }
        }
        _ => unreachable!("unexpected rpc method routed to submodule: {method}"),
    }
}
