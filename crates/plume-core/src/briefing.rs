use crate::{AccountId, MailCategory, MessageId};
use serde::{Deserialize, Serialize};
use std::collections::{HashMap, HashSet};

/// Category of a section in the Daily Inbox Briefing.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum BriefingSectionKind {
    /// Messages that require a direct reply from the user.
    UrgentReplies,
    /// Invoices, receipts, payment notices, and shipping/delivery updates.
    BillsAndDeliveries,
    /// Scheduled follow-ups, due reminders, and snoozed threads.
    FollowUps,
    /// Notable non-urgent highlights worth scanning.
    Highlights,
}

/// Relative urgency level of an individual briefing item.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Default, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum BriefingUrgency {
    /// Immediate attention recommended.
    High,
    /// Standard priority.
    #[default]
    Normal,
    /// Informational or low-priority item.
    Low,
}

/// A single grounded email summary item within a [`BriefingSection`].
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct BriefingItem {
    /// Verified local identifier of the originating message.
    pub message_id: MessageId,
    /// Canonical display name (or address fallback) of the sender.
    pub sender_name: String,
    /// Canonical subject line of the originating message.
    pub subject: String,
    /// Concise AI-generated or synthesized action summary for this message.
    pub summary: String,
    /// Urgency level for visual prioritization.
    #[serde(default)]
    pub urgency: BriefingUrgency,
    /// Unix timestamp (seconds) of the originating message.
    #[serde(default)]
    pub date_ts: i64,
    /// Whether the originating message is marked read in the local store.
    #[serde(default)]
    pub is_read: bool,
    /// Whether the originating message is starred/flagged in the local store.
    #[serde(default)]
    pub is_starred: bool,
    /// Whether the originating message is currently snoozed in the local store.
    #[serde(default)]
    pub is_snoozed: bool,
    /// Whether the originating message is archived in the local store.
    #[serde(default)]
    pub is_archived: bool,
}

/// A themed group of [`BriefingItem`] entries in an [`AiDailyBriefingResult`].
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct BriefingSection {
    /// Semantic kind of this section.
    pub kind: BriefingSectionKind,
    /// Localized section heading.
    pub title: String,
    /// Grounded email items belonging to this section.
    #[serde(default)]
    pub items: Vec<BriefingItem>,
}

/// Structured output of the `ai.daily_briefing` operation.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AiDailyBriefingResult {
    /// One-sentence executive summary of the inbox window.
    pub headline: String,
    /// Unix timestamp (seconds) when this briefing was generated.
    pub generated_at_ts: i64,
    /// Lookback window in hours used to gather briefing candidates.
    pub window_hours: u32,
    /// Number of local email candidates analyzed to produce this briefing.
    pub analyzed_count: usize,
    /// Non-empty briefing sections containing verified items.
    #[serde(default)]
    pub sections: Vec<BriefingSection>,
}

/// A verified clickable citation referencing a local email in [`AiAskInboxResult`].
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct InboxCitation {
    /// Verified local identifier of the cited message.
    pub message_id: MessageId,
    /// Canonical display name (or address fallback) of the sender.
    pub sender_name: String,
    /// Canonical subject line of the cited message.
    pub subject: String,
    /// Short preview snippet from the cited message.
    pub snippet: String,
    /// Unix timestamp (seconds) of the cited message.
    pub date_ts: i64,
}

/// Structured output of the `ai.ask_inbox` operation.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AiAskInboxResult {
    /// Grounded natural-language answer to the user's question.
    pub answer: String,
    /// Ordered, deduplicated citations verified against local retrieved candidates.
    #[serde(default)]
    pub citations: Vec<InboxCitation>,
    /// Number of local email candidates retrieved for this question.
    pub retrieved_count: usize,
}

/// Bounded local email context candidate supplied to briefing or Ask Inbox synthesis.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct RagEmailCandidate {
    /// Local message identifier.
    pub message_id: MessageId,
    /// Owning account identifier.
    pub account_id: AccountId,
    /// Sender display name (or fallback address if name is absent).
    pub sender_name: String,
    /// Sender email address.
    pub sender_addr: String,
    /// Email subject line.
    pub subject: String,
    /// Short message snippet.
    pub snippet: String,
    /// Bounded plain-text excerpt (at most 500 characters) from body or snippet.
    pub excerpt: String,
    /// Unix timestamp (seconds) of the message.
    pub date_ts: i64,
    /// Whether the message is marked read.
    pub is_read: bool,
    /// Whether the message is starred/flagged.
    pub is_starred: bool,
    /// Whether the message is flagged as needing a reply.
    pub needs_reply: bool,
    /// Whether the message has non-inline attachments.
    pub has_attachments: bool,
    /// Indexed filenames of non-inline attachments on this message.
    pub attachment_names: Vec<String>,
    /// Optional snooze wake-up timestamp (seconds).
    pub snooze_until_ts: Option<i64>,
    /// Optional follow-up reminder timestamp (seconds).
    pub follow_up_at_ts: Option<i64>,
    /// Triage category of the message.
    pub category: MailCategory,
}

const MAX_RAG_KEYWORDS: usize = 12;

const EN_STOPWORDS: &[&str] = &[
    "about", "above", "after", "all", "also", "am", "an", "and", "any", "are", "as", "at", "be",
    "been", "before", "being", "below", "between", "but", "by", "can", "check", "could", "did",
    "do", "does", "during", "email", "emails", "find", "for", "from", "give", "got", "had", "has",
    "have", "her", "here", "his", "how", "if", "in", "inbox", "into", "is", "it", "its", "just",
    "latest", "list", "mail", "many", "may", "me", "message", "messages", "might", "mine", "more",
    "most", "much", "must", "my", "need", "needs", "new", "no", "nor", "not", "of", "off", "on",
    "only", "onto", "or", "other", "our", "ours", "out", "over", "please", "recent", "recently",
    "received", "sent", "shall", "she", "should", "show", "so", "some", "such", "tell", "than",
    "that", "the", "their", "them", "then", "there", "these", "they", "this", "those", "through",
    "to", "too", "under", "up", "very", "was", "we", "were", "what", "when", "where", "which",
    "who", "whom", "whose", "why", "will", "with", "would", "you", "your", "yours",
];

const CJK_FILLER_PHRASES: &[&str] = &[
    "有没有",
    "有哪些",
    "是什么",
    "怎么样",
    "请帮我",
    "帮我查",
    "能不能",
    "可以吗",
    "为什么",
    "收件箱",
    "查一下",
    "看一下",
    "找一下",
    "搜一下",
    "请问",
    "帮我",
    "给我",
    "一下",
    "最近",
    "近期",
    "什么",
    "哪些",
    "哪里",
    "怎么",
    "发了",
    "发来",
    "发过",
    "收到",
    "邮箱",
    "邮件",
    "里面",
    "里边",
    "关于",
    "有关",
    "是否",
    "需要",
    "还有",
    "以及",
    "或者",
    "还是",
];

const CJK_FILLER_CHARS: &[char] = &[
    '的', '吗', '呢', '啊', '吧', '了', '着', '和', '与', '或', '及', '是', '我', '你', '他', '她',
    '它', '也', '么',
];

const GENERIC_RAG_INTENT_TOKENS: &[&str] = &[
    "附件",
    "attachment",
    "attachments",
    "file",
    "files",
    "pdf",
    "回复",
    "reply",
    "replies",
    "发票",
    "账单",
    "收据",
    "报价",
    "invoice",
    "invoices",
    "bill",
    "bills",
    "receipt",
    "receipts",
    "跟进",
    "稍后",
    "follow",
    "followup",
    "snooze",
    "snoozed",
];

/// Returns `true` when `token` is a generic intent keyword (attachments, replies, billing,
/// follow-ups) rather than a specific entity or topic keyword (e.g. a person, vendor, or project).
pub fn is_generic_rag_intent_token(token: &str) -> bool {
    let lower = token.to_ascii_lowercase();
    GENERIC_RAG_INTENT_TOKENS.contains(&lower.as_str())
}

fn is_cjk(c: char) -> bool {
    matches!(
        c as u32,
        0x4E00..=0x9FFF
            | 0x3400..=0x4DBF
            | 0xF900..=0xFAFF
            | 0x3040..=0x309F
            | 0x30A0..=0x30FF
            | 0xAC00..=0xD7AF
    )
}

fn push_unique_keyword(out: &mut Vec<String>, seen: &mut HashSet<String>, token: String) -> bool {
    if out.len() >= MAX_RAG_KEYWORDS {
        return false;
    }
    let key = token.to_ascii_lowercase();
    if seen.insert(key) {
        out.push(token);
    }
    out.len() < MAX_RAG_KEYWORDS
}

/// Extracts bilingual (English + CJK) search keywords from a natural-language inbox question
/// for local SQLite FTS5 trigram and escaped `LIKE` retrieval.
pub fn extract_rag_keywords(question: &str) -> Vec<String> {
    let mut cleaned = question.to_owned();
    for phrase in CJK_FILLER_PHRASES {
        if cleaned.contains(phrase) {
            cleaned = cleaned.replace(phrase, " ");
        }
    }

    let mut out = Vec::new();
    let mut seen = HashSet::new();
    let mut cjk_runs: Vec<Vec<char>> = Vec::new();

    // Pass 1: collect ASCII words and primary CJK terms so no segment is starved by
    // overlapping chunks from an earlier long CJK run.
    let chars: Vec<char> = cleaned.chars().collect();
    let mut i = 0;
    while i < chars.len() && out.len() < MAX_RAG_KEYWORDS {
        let ch = chars[i];
        if ch.is_ascii_alphanumeric() {
            let start = i;
            while i < chars.len() && chars[i].is_ascii_alphanumeric() {
                i += 1;
            }
            let word: String = chars[start..i].iter().collect();
            let lower = word.to_ascii_lowercase();
            if lower.len() >= 2 && !EN_STOPWORDS.contains(&lower.as_str()) {
                push_unique_keyword(&mut out, &mut seen, lower);
            }
        } else if is_cjk(ch) && !CJK_FILLER_CHARS.contains(&ch) {
            let start = i;
            while i < chars.len() && is_cjk(chars[i]) && !CJK_FILLER_CHARS.contains(&chars[i]) {
                i += 1;
            }
            let run = chars[start..i].to_vec();
            let len = run.len();
            if (2..=6).contains(&len) {
                let phrase: String = run.iter().collect();
                push_unique_keyword(&mut out, &mut seen, phrase);
                if len >= 4 {
                    cjk_runs.push(run);
                }
            } else if len > 6 {
                // Anchor head and tail 3-char trigrams first so both ends of a long run survive.
                let head: String = run[..3].iter().collect();
                push_unique_keyword(&mut out, &mut seen, head);
                let tail: String = run[len - 3..].iter().collect();
                push_unique_keyword(&mut out, &mut seen, tail);
                cjk_runs.push(run);
            }
        } else {
            i += 1;
        }
    }

    // Pass 2: expand compound (4..=6) and long (>6) CJK runs into boundary and overlapping
    // 3-char/2-char chunks so FTS5 trigram and 2-char LIKE both match cleanly.
    for run in &cjk_runs {
        if out.len() >= MAX_RAG_KEYWORDS {
            break;
        }
        let len = run.len();
        if (4..=6).contains(&len) {
            let boundary_slices: &[&[char]] = match len {
                4 => &[&run[..2], &run[2..]],
                5 => &[&run[..3], &run[3..], &run[..2], &run[2..]],
                _ => &[&run[..3], &run[3..], &run[..2], &run[len - 2..]],
            };
            for slice in boundary_slices {
                let chunk: String = slice.iter().collect();
                if !push_unique_keyword(&mut out, &mut seen, chunk) {
                    break;
                }
            }
        } else if len > 6 {
            for window in run.windows(3) {
                let chunk: String = window.iter().collect();
                if !push_unique_keyword(&mut out, &mut seen, chunk) {
                    break;
                }
            }
            for window in run.windows(2) {
                let chunk: String = window.iter().collect();
                if !push_unique_keyword(&mut out, &mut seen, chunk) {
                    break;
                }
            }
        }
    }

    out
}

/// Sanitizes an AI-produced [`AiDailyBriefingResult`] against the verified local
/// [`RagEmailCandidate`] slice: trims `message_id`, strips hallucinated IDs, overwrites
/// citation metadata from local candidates, fills blank summaries from candidate fallback
/// text (`snippet` → `excerpt` → `subject`), globally deduplicates messages across sections,
/// merges duplicate [`BriefingSectionKind`] sections preserving first-seen order and title,
/// and prunes empty sections.
pub fn sanitize_briefing_result(
    mut raw: AiDailyBriefingResult,
    candidates: &[RagEmailCandidate],
) -> AiDailyBriefingResult {
    let candidate_map: HashMap<&str, &RagEmailCandidate> = candidates
        .iter()
        .map(|c| (c.message_id.as_str(), c))
        .collect();
    let mut seen_ids: HashSet<String> = HashSet::new();
    let mut merged_sections: Vec<BriefingSection> = Vec::new();
    let mut kind_to_idx: HashMap<BriefingSectionKind, usize> = HashMap::new();

    for section in raw.sections {
        let items: Vec<BriefingItem> = section
            .items
            .into_iter()
            .filter_map(|mut item| {
                let trimmed_id = item.message_id.as_str().trim();
                let cand = candidate_map.get(trimmed_id)?;
                if !seen_ids.insert(cand.message_id.0.clone()) {
                    return None;
                }
                item.message_id = cand.message_id.clone();
                item.sender_name = cand.sender_name.clone();
                item.subject = cand.subject.clone();
                item.date_ts = cand.date_ts;
                item.is_read = cand.is_read;
                item.is_starred = cand.is_starred;
                item.is_snoozed = cand.snooze_until_ts.is_some();
                if item.summary.trim().is_empty() {
                    let fallback = [
                        cand.snippet.trim(),
                        cand.excerpt.trim(),
                        cand.subject.trim(),
                    ]
                    .into_iter()
                    .find(|s| !s.is_empty())
                    .unwrap_or("");
                    item.summary = fallback.to_owned();
                } else {
                    item.summary = item.summary.trim().to_owned();
                }
                Some(item)
            })
            .collect();

        if items.is_empty() {
            continue;
        }

        if let Some(&idx) = kind_to_idx.get(&section.kind) {
            merged_sections[idx].items.extend(items);
        } else {
            let idx = merged_sections.len();
            kind_to_idx.insert(section.kind, idx);
            merged_sections.push(BriefingSection {
                kind: section.kind,
                title: section.title,
                items,
            });
        }
    }

    raw.sections = merged_sections;
    raw
}

/// Sanitizes a list of cited message IDs against the verified local [`RagEmailCandidate`]
/// slice, preserving order, deduplicating IDs, and populating canonical [`InboxCitation`]s.
pub fn sanitize_ask_citations(
    cited_ids: &[String],
    candidates: &[RagEmailCandidate],
) -> Vec<InboxCitation> {
    let candidate_map: HashMap<&str, &RagEmailCandidate> = candidates
        .iter()
        .map(|c| (c.message_id.as_str(), c))
        .collect();
    let mut seen: HashSet<&str> = HashSet::new();
    let mut out = Vec::new();

    for raw_id in cited_ids {
        let trimmed = raw_id.trim();
        if let Some(cand) = candidate_map.get(trimmed)
            && seen.insert(cand.message_id.as_str())
        {
            out.push(InboxCitation {
                message_id: cand.message_id.clone(),
                sender_name: cand.sender_name.clone(),
                subject: cand.subject.clone(),
                snippet: cand.snippet.clone(),
                date_ts: cand.date_ts,
            });
        }
    }

    out
}

#[cfg(test)]
#[path = "briefing_tests.rs"]
mod tests;
