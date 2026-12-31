use super::accounts::{build_backend, resolve_account_secret};
use crate::{DaemonState, demo};
use plume_core::{
    CalendarInvite, SecretValue, extract_calendar_blocks_from_text, parse_calendar_invites,
};
use std::sync::Arc;

fn is_calendar_attachment(att: &plume_core::AttachmentMeta) -> bool {
    att.content_type.to_ascii_lowercase().contains("calendar")
        || att.filename.to_ascii_lowercase().ends_with(".ics")
}

fn push_unique_invites(
    invites: &mut Vec<CalendarInvite>,
    seen: &mut std::collections::HashSet<(String, String)>,
    parsed: Vec<CalendarInvite>,
) {
    for inv in parsed {
        let key = (inv.uid.clone(), inv.start_raw.clone());
        if seen.insert(key) {
            invites.push(inv);
        }
    }
}

const MAX_CALENDAR_ATTACHMENT_BYTES: u64 = 256 * 1024;
const CALENDAR_INVITE_CACHE_CAPACITY: usize = 128;

struct CalendarInviteCache {
    entries: std::collections::HashMap<String, Vec<CalendarInvite>>,
    order: std::collections::VecDeque<String>,
}

impl CalendarInviteCache {
    fn new() -> Self {
        Self {
            entries: std::collections::HashMap::new(),
            order: std::collections::VecDeque::new(),
        }
    }

    fn get(&self, key: &str) -> Option<Vec<CalendarInvite>> {
        self.entries.get(key).cloned()
    }

    fn insert(&mut self, key: String, value: Vec<CalendarInvite>) {
        if let Some(existing) = self.entries.get_mut(&key) {
            *existing = value;
            return;
        }
        while self.entries.len() >= CALENDAR_INVITE_CACHE_CAPACITY {
            if let Some(oldest) = self.order.pop_front() {
                self.entries.remove(&oldest);
            } else {
                break;
            }
        }
        self.order.push_back(key.clone());
        self.entries.insert(key, value);
    }
}

fn calendar_invite_cache() -> &'static std::sync::Mutex<CalendarInviteCache> {
    static CACHE: std::sync::OnceLock<std::sync::Mutex<CalendarInviteCache>> =
        std::sync::OnceLock::new();
    CACHE.get_or_init(|| std::sync::Mutex::new(CalendarInviteCache::new()))
}

pub(super) async fn populate_calendar_invites(
    state: &Arc<DaemonState>,
    detail: &mut plume_core::MessageDetail,
) {
    let mut invites: Vec<CalendarInvite> = Vec::new();
    let mut seen: std::collections::HashSet<(String, String)> = std::collections::HashSet::new();

    // 1. Parse calendar blocks embedded in plain text body first (zero I/O).
    for block in extract_calendar_blocks_from_text(&detail.text_body) {
        push_unique_invites(&mut invites, &mut seen, parse_calendar_invites(&block));
    }

    // 2. Parse `.ics` / `text/calendar` attachments.
    let cal_attachments: Vec<plume_core::AttachmentMeta> = detail
        .attachments
        .iter()
        .filter(|att| is_calendar_attachment(att))
        .cloned()
        .collect();

    if !cal_attachments.is_empty() {
        if state.config.demo_mode {
            for att in &cal_attachments {
                let (_, _, bytes) = demo::demo_attachment_bytes(&att.part_id);
                let text = String::from_utf8_lossy(&bytes);
                push_unique_invites(&mut invites, &mut seen, parse_calendar_invites(&text));
            }
        } else if invites.is_empty() {
            let mut to_fetch = Vec::new();
            for att in cal_attachments.iter().take(2) {
                if att.size_bytes > MAX_CALENDAR_ATTACHMENT_BYTES {
                    tracing::debug!(
                        message_id = %detail.summary.id,
                        part_id = %att.part_id,
                        size_bytes = att.size_bytes,
                        "skipping oversized calendar attachment fetch"
                    );
                    continue;
                }
                let cache_key = format!(
                    "{}|{}|{}|{}|{}",
                    detail.summary.account_id,
                    detail.summary.id,
                    att.part_id,
                    detail.summary.date_ts,
                    att.size_bytes
                );
                let cached = calendar_invite_cache()
                    .lock()
                    .ok()
                    .and_then(|c| c.get(&cache_key));
                if let Some(cached_invites) = cached {
                    push_unique_invites(&mut invites, &mut seen, cached_invites);
                } else {
                    to_fetch.push((att, cache_key));
                }
            }

            if !to_fetch.is_empty()
                && let Ok(cfg) = state
                    .store
                    .get_account_config(detail.summary.account_id.clone())
                    .await
            {
                let secret = resolve_account_secret(state, &cfg)
                    .await
                    .unwrap_or_else(|_| SecretValue::new(""));
                if let Ok(backend) = build_backend(&cfg, secret) {
                    for (att, cache_key) in to_fetch {
                        let fetch_fut = backend.fetch_attachment(
                            &detail.summary.folder_path,
                            detail.summary.uid,
                            &att.part_id,
                        );
                        match tokio::time::timeout(std::time::Duration::from_secs(4), fetch_fut)
                            .await
                        {
                            Ok(Ok((_, bytes))) => {
                                let parsed = if bytes.len() as u64 <= MAX_CALENDAR_ATTACHMENT_BYTES
                                {
                                    let text = String::from_utf8_lossy(&bytes);
                                    parse_calendar_invites(&text)
                                } else {
                                    Vec::new()
                                };
                                if let Ok(mut cache) = calendar_invite_cache().lock() {
                                    cache.insert(cache_key, parsed.clone());
                                }
                                push_unique_invites(&mut invites, &mut seen, parsed);
                            }
                            Ok(Err(err)) => {
                                tracing::debug!(
                                    message_id = %detail.summary.id,
                                    part_id = %att.part_id,
                                    error = %err,
                                    "best-effort calendar attachment fetch failed"
                                );
                            }
                            Err(_) => {
                                tracing::debug!(
                                    message_id = %detail.summary.id,
                                    part_id = %att.part_id,
                                    "best-effort calendar attachment fetch timed out"
                                );
                            }
                        }
                    }
                }
            }
        }
    }

    // 3. Fallback: scan HTML body if still empty.
    if invites.is_empty()
        && let Some(ref html) = detail.html_body
    {
        for block in extract_calendar_blocks_from_text(html) {
            push_unique_invites(&mut invites, &mut seen, parse_calendar_invites(&block));
        }
    }

    detail.calendar_invites = invites;
}
