#![forbid(unsafe_code)]

use plume_core::{
    MessageId, RagEmailCandidate, extract_rag_keywords, is_generic_rag_intent_token,
};
use plume_protocol::AiAskHistoryTurn;
use std::collections::HashSet;

const CROSS_LANGUAGE_DOMAIN_PAIRS: &[(&[&str], &[&str])] = &[
    (
        &["发票", "账单", "收据", "付款", "报销", "扣款"],
        &["invoice", "receipt", "billing", "payment"],
    ),
    (
        &["合同", "协议", "续约", "续费", "条款", "签署"],
        &["contract", "agreement", "renewal"],
    ),
    (
        &["报价", "报价单", "预算", "费用", "价格"],
        &["quote", "pricing", "budget"],
    ),
    (
        &["会议", "日程", "邀请", "排期", "议程"],
        &["meeting", "schedule", "invite"],
    ),
    (
        &["物流", "快递", "运单", "发货", "航班", "机票", "酒店"],
        &["shipping", "tracking", "flight", "hotel"],
    ),
    (
        &["面试", "录用", "薪资", "入职", "招聘"],
        &["interview", "offer", "compensation"],
    ),
    (
        &["安全", "登录", "验证码", "密码", "告警"],
        &["security", "login", "verification"],
    ),
];

pub(super) fn is_follow_up_like_question(question: &str, entity_keyword_count: usize) -> bool {
    if entity_keyword_count <= 1 {
        return true;
    }
    let lower = question.to_ascii_lowercase();
    const ZH_MARKERS: &[&str] = &[
        "上面", "刚才", "之前", "那封", "这些", "第", "多少钱", "截止", "翻成", "翻译", "起草",
        "汇总", "总结", "详细", "补充", "还有吗",
    ];
    const EN_MARKERS: &[&str] = &[
        "that", "those", "above", "previous", "earlier", "second", "first", "translate", "draft",
        "follow up", "follow-up", "how much", "deadline", "when is", "summarize", "detail",
    ];
    ZH_MARKERS.iter().any(|m| question.contains(m))
        || EN_MARKERS.iter().any(|m| lower.contains(m))
}

/// Expands an Ask My Inbox query with deterministic ZH↔EN domain synonyms and merges
/// non-generic anchor keywords from recent conversation turns when handling follow-up questions.
pub(crate) fn expand_cross_language_rag_query(
    question: &str,
    history: &[AiAskHistoryTurn],
) -> String {
    let trimmed = question.trim();
    if trimmed.is_empty() {
        return String::new();
    }

    let base_lower = trimmed.to_ascii_lowercase();
    let current_keywords = extract_rag_keywords(trimmed);
    let mut seen: HashSet<String> = current_keywords
        .iter()
        .map(|kw| kw.to_ascii_lowercase())
        .collect();
    let current_entity_count = current_keywords
        .iter()
        .filter(|kw| !is_generic_rag_intent_token(kw))
        .count();

    let mut additions: Vec<String> = Vec::new();
    let mut push_token = |token: &str, max_total: usize| -> bool {
        if additions.len() >= max_total {
            return false;
        }
        let lower = token.to_ascii_lowercase();
        if base_lower.contains(&lower) || !seen.insert(lower) {
            return false;
        }
        additions.push(token.to_owned());
        true
    };

    let mut history_anchor_text = String::new();
    if !history.is_empty() && is_follow_up_like_question(trimmed, current_entity_count) {
        let mut added_anchors = 0usize;
        for turn in history.iter().rev().take(2) {
            for src in [&turn.question, &turn.answer] {
                for kw in extract_rag_keywords(src) {
                    if !is_generic_rag_intent_token(&kw) && push_token(&kw, 4) {
                        added_anchors += 1;
                        history_anchor_text.push(' ');
                        history_anchor_text.push_str(&kw);
                    }
                    if added_anchors >= 4 {
                        break;
                    }
                }
                if added_anchors >= 2 {
                    break;
                }
            }
            if added_anchors >= 4 {
                break;
            }
        }
    }

    let combined_check = if history_anchor_text.is_empty() {
        trimmed.to_owned()
    } else {
        format!("{trimmed} {history_anchor_text}")
    };
    let combined_lower = combined_check.to_ascii_lowercase();
    for (zh_terms, en_terms) in CROSS_LANGUAGE_DOMAIN_PAIRS {
        if zh_terms.iter().any(|t| combined_check.contains(t)) {
            for en in en_terms.iter().take(3) {
                push_token(en, 8);
            }
        }
        if en_terms.iter().any(|t| combined_lower.contains(t)) {
            for zh in zh_terms.iter().take(2) {
                push_token(zh, 8);
            }
        }
    }

    if additions.is_empty() {
        trimmed.to_owned()
    } else {
        format!("{trimmed} {}", additions.join(" "))
    }
}

/// Collects up to `max_ids` deduplicated `MessageId`s cited across the most recent 2 turns
/// in reverse chronological order (newest turn first).
pub(super) fn collect_pinned_cited_ids(
    history: &[AiAskHistoryTurn],
    max_ids: usize,
) -> Vec<MessageId> {
    if max_ids == 0 || history.is_empty() {
        return Vec::new();
    }
    let mut out = Vec::with_capacity(max_ids.min(8));
    let mut seen = HashSet::new();
    for turn in history.iter().rev().take(2) {
        for raw_id in &turn.cited_message_ids {
            let trimmed = raw_id.trim();
            if trimmed.is_empty() {
                continue;
            }
            if seen.insert(trimmed.to_owned()) {
                out.push(MessageId::new(trimmed));
                if out.len() >= max_ids {
                    return out;
                }
            }
        }
    }
    out
}

/// Merges directly hydrated `pinned` cited candidates with freshly `retrieved` RAG candidates,
/// deduplicating by `message_id` and capping total count at `max_total`.
pub(super) fn merge_pinned_rag_candidates(
    pinned: Vec<RagEmailCandidate>,
    retrieved: Vec<RagEmailCandidate>,
    prioritize_pinned: bool,
    max_total: usize,
) -> Vec<RagEmailCandidate> {
    if max_total == 0 {
        return Vec::new();
    }
    let mut merged = Vec::with_capacity(max_total);
    let mut seen = HashSet::new();
    let (first, second) = if prioritize_pinned {
        (pinned, retrieved)
    } else {
        (retrieved, pinned)
    };
    for cand in first.into_iter().chain(second) {
        if seen.insert(cand.message_id.0.clone()) {
            merged.push(cand);
            if merged.len() >= max_total {
                break;
            }
        }
    }
    merged
}
