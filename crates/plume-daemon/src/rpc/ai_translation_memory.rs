#![forbid(unsafe_code)]

use super::{map_store_err, ok_serialized, parse_params};
use crate::DaemonState;
use plume_protocol::{
    ERR_INVALID_PARAMS, RpcResponse, SenderTranslationOverride, TranslationMemoryDeleteParams,
    TranslationMemoryEntry, TranslationMemoryKindBreakdown, TranslationMemoryLangBreakdown,
    TranslationMemoryListParams, TranslationMemoryListResult, TranslationMemoryMutationResult,
    TranslationMemoryPurgeParams, TranslationMemorySummaryResult,
};
use plume_store::{
    StoredSenderTranslationOverride, StoredTranslationKindBreakdown,
    StoredTranslationLangBreakdown, StoredTranslationMemoryEntry, StoredTranslationMemorySummary,
    ops::{normalize_language_code, normalize_translation_kind_filter},
};
use serde_json::Value;
use std::collections::{BTreeMap, HashSet};
use std::sync::{Arc, Mutex, OnceLock};

const DEFAULT_LIST_LIMIT: usize = 50;
const MAX_LIST_LIMIT: usize = 200;

static DEMO_DELETED_KEYS: OnceLock<Mutex<HashSet<String>>> = OnceLock::new();

fn demo_deleted_keys() -> &'static Mutex<HashSet<String>> {
    DEMO_DELETED_KEYS.get_or_init(|| Mutex::new(HashSet::new()))
}

pub(super) async fn dispatch(
    state: &Arc<DaemonState>,
    id: String,
    method: &str,
    params: Value,
) -> RpcResponse {
    match method {
        "ai.translation_memory_summary" => handle_summary(state, &id).await,
        "ai.translation_memory_list" => handle_list(state, &id, params).await,
        "ai.translation_memory_delete" => handle_delete(state, &id, params).await,
        "ai.translation_memory_purge" => handle_purge(state, &id, params).await,
        _ => unreachable!("unexpected rpc method routed to ai_translation_memory: {method}"),
    }
}

async fn handle_summary(state: &Arc<DaemonState>, id: &str) -> RpcResponse {
    let summary = match state.store.translation_memory_summary().await {
        Ok(s) => s,
        Err(err) => return map_store_err(id, err),
    };

    if should_use_demo_overlay(state, &summary) {
        let now_ts = time::OffsetDateTime::now_utc().unix_timestamp();
        let demo_entries = active_demo_entries(now_ts);
        let merged_overrides = merge_demo_sender_overrides(summary.sender_overrides, now_ts);
        return ok_serialized(
            id,
            build_demo_summary(&demo_entries, merged_overrides),
        );
    }

    ok_serialized(id, map_stored_summary(summary, false))
}

async fn handle_list(state: &Arc<DaemonState>, id: &str, params: Value) -> RpcResponse {
    let p: TranslationMemoryListParams = match parse_params(params) {
        Ok(v) => v,
        Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
    };
    let limit = p
        .limit
        .unwrap_or(DEFAULT_LIST_LIMIT)
        .clamp(1, MAX_LIST_LIMIT);
    let offset = p.offset.unwrap_or(0);

    let summary = match state.store.translation_memory_summary().await {
        Ok(s) => s,
        Err(err) => return map_store_err(id, err),
    };

    if should_use_demo_overlay(state, &summary) {
        let now_ts = time::OffsetDateTime::now_utc().unix_timestamp();
        let filtered = filter_demo_entries(
            active_demo_entries(now_ts),
            p.query.as_deref(),
            p.kind.as_deref(),
            p.target_language.as_deref(),
        );
        let total_matched = filtered.len() as u64;
        let entries = filtered.into_iter().skip(offset).take(limit).collect();
        return ok_serialized(
            id,
            TranslationMemoryListResult {
                total_matched,
                entries,
                is_demo_seeded: true,
            },
        );
    }

    match state
        .store
        .translation_memory_list(p.query, p.kind, p.target_language, limit, offset)
        .await
    {
        Ok(list) => ok_serialized(
            id,
            TranslationMemoryListResult {
                total_matched: list.total_matched,
                entries: list.entries.into_iter().map(map_stored_entry).collect(),
                is_demo_seeded: false,
            },
        ),
        Err(err) => map_store_err(id, err),
    }
}

async fn handle_delete(state: &Arc<DaemonState>, id: &str, params: Value) -> RpcResponse {
    let p: TranslationMemoryDeleteParams = match parse_params(params) {
        Ok(v) => v,
        Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
    };
    let (mut deleted_count, mut reclaimed_bytes) = match state
        .store
        .translation_memory_delete(p.cache_keys.clone())
        .await
    {
        Ok(res) => res,
        Err(err) => return map_store_err(id, err),
    };

    if state.config.demo_mode && !p.cache_keys.is_empty() {
        let now_ts = time::OffsetDateTime::now_utc().unix_timestamp();
        let requested: HashSet<&str> = p
            .cache_keys
            .iter()
            .map(|k| k.trim())
            .filter(|k| !k.is_empty())
            .collect();
        let active = active_demo_entries(now_ts);
        let mut guard = demo_deleted_keys()
            .lock()
            .unwrap_or_else(|e| e.into_inner());
        for entry in active {
            if requested.contains(entry.cache_key.as_str()) && guard.insert(entry.cache_key) {
                deleted_count = deleted_count.saturating_add(1);
                reclaimed_bytes = reclaimed_bytes.saturating_add(entry.byte_size);
            }
        }
    }

    ok_serialized(
        id,
        TranslationMemoryMutationResult {
            deleted_count,
            reclaimed_bytes,
        },
    )
}

async fn handle_purge(state: &Arc<DaemonState>, id: &str, params: Value) -> RpcResponse {
    let p: TranslationMemoryPurgeParams = match parse_params(params) {
        Ok(v) => v,
        Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
    };
    let now_ts = time::OffsetDateTime::now_utc().unix_timestamp();

    let (mut deleted_count, mut reclaimed_bytes) = match state
        .store
        .translation_memory_purge(
            p.kind.clone(),
            p.target_language.clone(),
            p.older_than_days,
            now_ts,
        )
        .await
    {
        Ok(res) => res,
        Err(err) => return map_store_err(id, err),
    };

    if state.config.demo_mode {
        let cutoff_ts = p
            .older_than_days
            .map(|days| now_ts.saturating_sub(i64::from(days) * 86_400));
        let matching = filter_demo_entries(
            active_demo_entries(now_ts),
            None,
            p.kind.as_deref(),
            p.target_language.as_deref(),
        );
        let mut guard = demo_deleted_keys()
            .lock()
            .unwrap_or_else(|e| e.into_inner());
        for entry in matching {
            if let Some(cutoff) = cutoff_ts
                && entry.created_at_ts > cutoff
            {
                continue;
            }
            if guard.insert(entry.cache_key) {
                deleted_count = deleted_count.saturating_add(1);
                reclaimed_bytes = reclaimed_bytes.saturating_add(entry.byte_size);
            }
        }
    }

    ok_serialized(
        id,
        TranslationMemoryMutationResult {
            deleted_count,
            reclaimed_bytes,
        },
    )
}

fn should_use_demo_overlay(
    state: &DaemonState,
    summary: &StoredTranslationMemorySummary,
) -> bool {
    state.config.demo_mode && summary.total_entries <= 1
}

fn map_stored_summary(
    s: StoredTranslationMemorySummary,
    is_demo_seeded: bool,
) -> TranslationMemorySummaryResult {
    TranslationMemorySummaryResult {
        total_entries: s.total_entries,
        total_bytes: s.total_bytes,
        oldest_created_at_ts: s.oldest_created_at_ts,
        newest_created_at_ts: s.newest_created_at_ts,
        by_kind: s
            .by_kind
            .into_iter()
            .map(
                |StoredTranslationKindBreakdown {
                     kind,
                     count,
                     total_bytes,
                 }| TranslationMemoryKindBreakdown {
                    kind,
                    count,
                    total_bytes,
                },
            )
            .collect(),
        by_target_language: s
            .by_target_language
            .into_iter()
            .map(
                |StoredTranslationLangBreakdown {
                     target_language,
                     count,
                     total_bytes,
                 }| TranslationMemoryLangBreakdown {
                    target_language,
                    count,
                    total_bytes,
                },
            )
            .collect(),
        sender_overrides: s
            .sender_overrides
            .into_iter()
            .map(map_stored_override)
            .collect(),
        is_demo_seeded,
    }
}

fn map_stored_override(o: StoredSenderTranslationOverride) -> SenderTranslationOverride {
    SenderTranslationOverride {
        sender_addr: o.sender_addr,
        auto_translate: o.auto_translate,
        display_mode: o.display_mode,
        engine: o.engine,
        updated_at_ts: o.updated_at_ts,
    }
}

fn map_stored_entry(e: StoredTranslationMemoryEntry) -> TranslationMemoryEntry {
    TranslationMemoryEntry {
        cache_key: e.cache_key,
        kind: e.kind,
        target_language: e.target_language,
        source_language: e.source_language,
        subject_preview: e.subject_preview,
        body_preview: e.body_preview,
        byte_size: e.byte_size,
        created_at_ts: e.created_at_ts,
    }
}

fn active_demo_entries(now_ts: i64) -> Vec<TranslationMemoryEntry> {
    let deleted = demo_deleted_keys()
        .lock()
        .unwrap_or_else(|e| e.into_inner())
        .clone();
    demo_seeded_entries(now_ts)
        .into_iter()
        .filter(|e| !deleted.contains(&e.cache_key))
        .collect()
}

fn filter_demo_entries(
    entries: Vec<TranslationMemoryEntry>,
    query: Option<&str>,
    kind_filter: Option<&str>,
    target_language: Option<&str>,
) -> Vec<TranslationMemoryEntry> {
    let kind_norm = normalize_translation_kind_filter(kind_filter);
    let lang_norm = target_language
        .map(str::trim)
        .filter(|s| !s.is_empty() && !s.eq_ignore_ascii_case("all"))
        .map(normalize_language_code);
    let query_lower = query
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(str::to_lowercase);

    entries
        .into_iter()
        .filter(|e| {
            if let Some(k) = kind_norm
                && e.kind != k
            {
                return false;
            }
            if let Some(ref lang) = lang_norm
                && &e.target_language != lang
            {
                return false;
            }
            if let Some(ref q) = query_lower {
                let hay = format!(
                    "{} {} {} {}",
                    e.cache_key, e.subject_preview, e.body_preview, e.target_language
                )
                .to_lowercase();
                if !hay.contains(q) {
                    return false;
                }
            }
            true
        })
        .collect()
}

fn build_demo_summary(
    entries: &[TranslationMemoryEntry],
    sender_overrides: Vec<SenderTranslationOverride>,
) -> TranslationMemorySummaryResult {
    let mut total_bytes: u64 = 0;
    let mut oldest: Option<i64> = None;
    let mut newest: Option<i64> = None;
    let mut kind_map: BTreeMap<String, (u64, u64)> = BTreeMap::new();
    let mut lang_map: BTreeMap<String, (u64, u64)> = BTreeMap::new();

    for e in entries {
        total_bytes = total_bytes.saturating_add(e.byte_size);
        oldest = Some(oldest.map_or(e.created_at_ts, |v| v.min(e.created_at_ts)));
        newest = Some(newest.map_or(e.created_at_ts, |v| v.max(e.created_at_ts)));
        let k = kind_map.entry(e.kind.clone()).or_insert((0, 0));
        k.0 += 1;
        k.1 += e.byte_size;
        let l = lang_map.entry(e.target_language.clone()).or_insert((0, 0));
        l.0 += 1;
        l.1 += e.byte_size;
    }

    let mut by_kind = Vec::new();
    for k in ["reader", "stream", "list_row"] {
        if let Some((count, bytes)) = kind_map.remove(k) {
            by_kind.push(TranslationMemoryKindBreakdown {
                kind: k.to_owned(),
                count,
                total_bytes: bytes,
            });
        }
    }

    let mut by_target_language: Vec<TranslationMemoryLangBreakdown> = lang_map
        .into_iter()
        .map(|(target_language, (count, total_bytes))| TranslationMemoryLangBreakdown {
            target_language,
            count,
            total_bytes,
        })
        .collect();
    by_target_language.sort_by(|a, b| {
        b.count
            .cmp(&a.count)
            .then_with(|| a.target_language.cmp(&b.target_language))
    });

    TranslationMemorySummaryResult {
        total_entries: entries.len() as u64,
        total_bytes,
        oldest_created_at_ts: oldest,
        newest_created_at_ts: newest,
        by_kind,
        by_target_language,
        sender_overrides,
        is_demo_seeded: true,
    }
}

fn merge_demo_sender_overrides(
    existing: Vec<StoredSenderTranslationOverride>,
    now_ts: i64,
) -> Vec<SenderTranslationOverride> {
    let mut out: Vec<SenderTranslationOverride> =
        existing.into_iter().map(map_stored_override).collect();
    let existing_addrs: HashSet<String> = out.iter().map(|o| o.sender_addr.clone()).collect();
    let defaults = [
        SenderTranslationOverride {
            sender_addr: "tanaka@sakura-robotics.co.jp".to_owned(),
            auto_translate: Some(true),
            display_mode: Some("bilingual".to_owned()),
            engine: Some("ai".to_owned()),
            updated_at_ts: now_ts - 3_600,
        },
        SenderTranslationOverride {
            sender_addr: "h.weber@munich-sensors.de".to_owned(),
            auto_translate: Some(true),
            display_mode: Some("bilingual".to_owned()),
            engine: Some("ai".to_owned()),
            updated_at_ts: now_ts - 28_800,
        },
        SenderTranslationOverride {
            sender_addr: "claire.dupont@atelier-paris.fr".to_owned(),
            auto_translate: Some(true),
            display_mode: Some("translated".to_owned()),
            engine: Some("ai".to_owned()),
            updated_at_ts: now_ts - 86_400 * 3,
        },
        SenderTranslationOverride {
            sender_addr: "eng-alerts@plume.dev".to_owned(),
            auto_translate: Some(false),
            display_mode: Some("original".to_owned()),
            engine: None,
            updated_at_ts: now_ts - 86_400 * 5,
        },
    ];
    for item in defaults {
        if !existing_addrs.contains(&item.sender_addr) {
            out.push(item);
        }
    }
    out
}

fn demo_seeded_entries(now_ts: i64) -> Vec<TranslationMemoryEntry> {
    vec![
        TranslationMemoryEntry {
            cache_key: "ai.translate_stream:msg-jp-01:a4f91e02:zh-Hans:business:g1:demo".to_owned(),
            kind: "stream".to_owned(),
            target_language: "zh-Hans".to_owned(),
            source_language: Some("ja".to_owned()),
            subject_preview: "【季度合作评审】东京研发中心 SLA 与接口速率限制确认".to_owned(),
            body_preview: "田中先生来信确认 Q2 交付节点：响应接口并发配额提升至 120 RPS，并在合同附件中明确服务等级协议与速率限制告警阈值。".to_owned(),
            byte_size: 4_860,
            created_at_ts: now_ts - 7_200,
        },
        TranslationMemoryEntry {
            cache_key: "ai.translate_stream:msg-de-02:91bc2d44:zh-Hans:technical:g1:demo".to_owned(),
            kind: "stream".to_owned(),
            target_language: "zh-Hans".to_owned(),
            source_language: Some("de".to_owned()),
            subject_preview: "慕尼黑硬件实验室：Responses API 限流阈值与固件签发清单".to_owned(),
            body_preview: "Weber 博士同步了工业传感器联调报告：通过 Responses API 流式上报遥测数据时触发了限流阈值，建议按服务级别协议 (SLA) 调整退避窗口。".to_owned(),
            byte_size: 5_420,
            created_at_ts: now_ts - 86_400,
        },
        TranslationMemoryEntry {
            cache_key: "tr:email:msg-en-03:zh-Hans".to_owned(),
            kind: "reader".to_owned(),
            target_language: "zh-Hans".to_owned(),
            source_language: Some("en".to_owned()),
            subject_preview: "Q2 企业年度经常性收入 (ARR) 续约条款与 Responses API 迁移计划".to_owned(),
            body_preview: "北美客户成功团队已完成续约草案复核，核心指标聚焦年度营收增长与 Responses API 稳定性，预计周五前签署最终版本。".to_owned(),
            byte_size: 6_180,
            created_at_ts: now_ts - 86_400 * 3,
        },
        TranslationMemoryEntry {
            cache_key: "list_row|msg-fr-04|zh-Hans".to_owned(),
            kind: "list_row".to_owned(),
            target_language: "zh-Hans".to_owned(),
            source_language: Some("fr".to_owned()),
            subject_preview: "巴黎设计工作室：秋季品牌视觉手册与双语排版校对".to_owned(),
            body_preview: "Claire 附上了新版字体间距与浅色纸面配色规范，邀请产品团队在下周二前反馈微调意见。".to_owned(),
            byte_size: 1_940,
            created_at_ts: now_ts - 86_400 * 9,
        },
        TranslationMemoryEntry {
            cache_key: "tr:email:msg-zh-05:en".to_owned(),
            kind: "reader".to_owned(),
            target_language: "en".to_owned(),
            source_language: Some("zh-Hans".to_owned()),
            subject_preview: "Plume Mail Release Notes: Offline Queue & Bilingual Reader Upgrades".to_owned(),
            body_preview: "Engineering summary covering SQLite WAL indexing improvements, streaming glossary enforcement, and zero-flicker bilingual reading pane performance.".to_owned(),
            byte_size: 4_310,
            created_at_ts: now_ts - 86_400 * 18,
        },
        TranslationMemoryEntry {
            cache_key: "list_row|msg-ja-06|en".to_owned(),
            kind: "list_row".to_owned(),
            target_language: "en".to_owned(),
            source_language: Some("ja".to_owned()),
            subject_preview: "Tokyo Partner Logistics: Customs Clearance & Sample Shipment #882".to_owned(),
            body_preview: "Updated air-freight tracking numbers for prototype units departing Haneda with signed commercial invoice attached.".to_owned(),
            byte_size: 1_720,
            created_at_ts: now_ts - 86_400 * 34,
        },
    ]
}
