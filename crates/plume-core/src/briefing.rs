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
mod tests {
    use super::*;

    fn sample_candidate(
        id: &str,
        sender_name: &str,
        subject: &str,
        snippet: &str,
        date_ts: i64,
    ) -> RagEmailCandidate {
        RagEmailCandidate {
            message_id: MessageId::new(id),
            account_id: AccountId::new("work"),
            sender_name: sender_name.to_owned(),
            sender_addr: "sender@example.com".to_owned(),
            subject: subject.to_owned(),
            snippet: snippet.to_owned(),
            excerpt: snippet.to_owned(),
            date_ts,
            is_read: false,
            is_starred: false,
            needs_reply: false,
            has_attachments: false,
            attachment_names: Vec::new(),
            snooze_until_ts: None,
            follow_up_at_ts: None,
            category: MailCategory::Primary,
        }
    }

    #[test]
    fn json_contract_roundtrip_and_defaults() {
        let raw_json = r#"{
            "headline": "2 urgent replies waiting",
            "generated_at_ts": 1740300000,
            "window_hours": 24,
            "analyzed_count": 5,
            "sections": [
                {
                    "kind": "urgent_replies",
                    "title": "Urgent Replies",
                    "items": [
                        {
                            "message_id": "work:INBOX:1",
                            "sender_name": "Alice",
                            "subject": "Q2 Plan",
                            "summary": "Needs sign-off today"
                        }
                    ]
                },
                {
                    "kind": "bills_and_deliveries",
                    "title": "Bills & Deliveries"
                }
            ]
        }"#;
        let parsed: AiDailyBriefingResult = serde_json::from_str(raw_json).unwrap();
        assert_eq!(parsed.sections.len(), 2);
        assert_eq!(parsed.sections[0].kind, BriefingSectionKind::UrgentReplies);
        assert_eq!(parsed.sections[0].items[0].urgency, BriefingUrgency::Normal);
        assert_eq!(parsed.sections[0].items[0].date_ts, 0);
        assert_eq!(
            parsed.sections[1].kind,
            BriefingSectionKind::BillsAndDeliveries
        );
        assert!(parsed.sections[1].items.is_empty());

        let ask_json = r#"{"answer":"Here is the invoice.","retrieved_count":3}"#;
        let ask: AiAskInboxResult = serde_json::from_str(ask_json).unwrap();
        assert!(ask.citations.is_empty());
        assert_eq!(ask.retrieved_count, 3);
    }

    #[test]
    fn extract_rag_keywords_handles_chinese_questions_and_entities() {
        let kw = extract_rag_keywords("请问林知遥最近发了什么附件？");
        assert!(
            kw.iter().any(|k| k == "林知遥"),
            "expected '林知遥' in {kw:?}"
        );
        assert!(kw.iter().any(|k| k == "附件"), "expected '附件' in {kw:?}");
        assert!(
            !kw.iter().any(|k| k == "请问" || k == "最近" || k == "什么"),
            "filler particles should be stripped: {kw:?}"
        );

        let kw_bills = extract_rag_keywords("帮我查一下邮箱里面有哪些发票和账单的邮件吗");
        assert!(kw_bills.iter().any(|k| k == "发票"), "got {kw_bills:?}");
        assert!(kw_bills.iter().any(|k| k == "账单"), "got {kw_bills:?}");
    }

    #[test]
    fn extract_rag_keywords_preserves_word_forming_cjk_chars_and_splits_conjunctions() {
        let kw_followup = extract_rag_keywords("有哪些需要跟进的邮件？");
        assert!(
            kw_followup.iter().any(|k| k == "跟进"),
            "expected '跟进' preserved in {kw_followup:?}"
        );

        let kw_repay = extract_rag_keywords("信用卡还款");
        assert!(
            kw_repay.iter().any(|k| k == "还款"),
            "expected '还款' preserved in {kw_repay:?}"
        );

        let kw_expired = extract_rag_keywords("密码过期");
        assert!(
            kw_expired.iter().any(|k| k == "过期"),
            "expected '过期' preserved in {kw_expired:?}"
        );

        let kw_or_bills = extract_rag_keywords("最近有哪些发票或账单？");
        assert!(
            kw_or_bills.iter().any(|k| k == "发票"),
            "expected '发票' in {kw_or_bills:?}"
        );
        assert!(
            kw_or_bills.iter().any(|k| k == "账单"),
            "expected '账单' in {kw_or_bills:?}"
        );
        assert!(
            !kw_or_bills.iter().any(|k| k == "发票或账单"),
            "should split on '或', got {kw_or_bills:?}"
        );

        let kw_and = extract_rag_keywords("合同及报价单");
        assert!(
            kw_and.iter().any(|k| k == "合同"),
            "expected '合同' in {kw_and:?}"
        );
        assert!(
            kw_and.iter().any(|k| k == "报价单"),
            "expected '报价单' in {kw_and:?}"
        );
    }

    #[test]
    fn extract_rag_keywords_handles_compound_and_long_cjk_runs() {
        let kw = extract_rag_keywords("阿里云发票和季度产品路线图报价单");
        assert!(kw.iter().any(|k| k == "阿里云"), "got {kw:?}");
        assert!(kw.iter().any(|k| k == "发票"), "got {kw:?}");
        assert!(kw.iter().any(|k| k == "报价单"), "got {kw:?}");
        assert!(kw.len() <= 12);
    }

    #[test]
    fn extract_rag_keywords_handles_english_stopwords_dedup_and_cap() {
        let kw = extract_rag_keywords(
            "What are the latest invoices and Invoice PDFs from Stripe about Q2 billing?",
        );
        assert!(kw.iter().any(|k| k.eq_ignore_ascii_case("invoices")));
        assert!(kw.iter().any(|k| k.eq_ignore_ascii_case("stripe")));
        assert!(kw.iter().any(|k| k.eq_ignore_ascii_case("q2")));
        assert!(kw.iter().any(|k| k.eq_ignore_ascii_case("billing")));
        assert!(!kw.iter().any(|k| k.eq_ignore_ascii_case("what")));
        assert!(!kw.iter().any(|k| k.eq_ignore_ascii_case("the")));
        assert!(!kw.iter().any(|k| k.eq_ignore_ascii_case("from")));
        assert!(kw.len() <= 12);

        // Case-insensitive dedup
        let kw_dup = extract_rag_keywords("Stripe stripe STRIPE");
        assert_eq!(kw_dup.len(), 1);
    }

    #[test]
    fn sanitize_briefing_result_strips_hallucinations_canonicalizes_and_dedups() {
        let candidates = vec![
            sample_candidate(
                "work:INBOX:10",
                "林知遥",
                "Q2 产品路线图与报价单",
                "附上最新版报价单 PDF",
                1_740_250_000,
            ),
            sample_candidate(
                "work:INBOX:11",
                "Stripe Billing",
                "Invoice #INV-4092",
                "Amount due $49.00",
                1_740_260_000,
            ),
        ];

        let raw = AiDailyBriefingResult {
            headline: "2 items need attention".to_owned(),
            generated_at_ts: 1_740_300_000,
            window_hours: 24,
            analyzed_count: 2,
            sections: vec![
                BriefingSection {
                    kind: BriefingSectionKind::UrgentReplies,
                    title: "Urgent Replies".to_owned(),
                    items: vec![
                        BriefingItem {
                            message_id: MessageId::new("work:INBOX:10"),
                            sender_name: "Spoofed Name".to_owned(),
                            subject: "Spoofed Subject".to_owned(),
                            summary: "Please confirm the Q2 quote".to_owned(),
                            urgency: BriefingUrgency::High,
                            date_ts: 123,
                        },
                        // Duplicate (same section.kind + message_id) -> must be dropped
                        BriefingItem {
                            message_id: MessageId::new("work:INBOX:10"),
                            sender_name: "Dup".to_owned(),
                            subject: "Dup".to_owned(),
                            summary: "Duplicate summary".to_owned(),
                            urgency: BriefingUrgency::Normal,
                            date_ts: 456,
                        },
                        // Hallucinated ID -> must be dropped
                        BriefingItem {
                            message_id: MessageId::new("work:INBOX:9999"),
                            sender_name: "Ghost".to_owned(),
                            subject: "Fake".to_owned(),
                            summary: "Hallucinated".to_owned(),
                            urgency: BriefingUrgency::High,
                            date_ts: 789,
                        },
                    ],
                },
                // Section whose only item is hallucinated -> entire section must be dropped
                BriefingSection {
                    kind: BriefingSectionKind::FollowUps,
                    title: "Follow-Ups".to_owned(),
                    items: vec![BriefingItem {
                        message_id: MessageId::new("nonexistent-id"),
                        sender_name: "Nobody".to_owned(),
                        subject: "Nothing".to_owned(),
                        summary: "Fake".to_owned(),
                        urgency: BriefingUrgency::Low,
                        date_ts: 0,
                    }],
                },
            ],
        };

        let sanitized = sanitize_briefing_result(raw, &candidates);
        assert_eq!(sanitized.sections.len(), 1);
        assert_eq!(
            sanitized.sections[0].kind,
            BriefingSectionKind::UrgentReplies
        );
        assert_eq!(sanitized.sections[0].items.len(), 1);
        let item = &sanitized.sections[0].items[0];
        assert_eq!(item.message_id, MessageId::new("work:INBOX:10"));
        assert_eq!(item.sender_name, "林知遥");
        assert_eq!(item.subject, "Q2 产品路线图与报价单");
        assert_eq!(item.date_ts, 1_740_250_000);
        assert_eq!(item.summary, "Please confirm the Q2 quote");
        assert_eq!(item.urgency, BriefingUrgency::High);
    }

    #[test]
    fn sanitize_briefing_result_merges_duplicate_kinds_trims_ids_dedups_globally_and_fills_blank_summary()
     {
        let mut c_excerpt_only =
            sample_candidate("work:INBOX:20", "Ops", "Deploy Notice", "   ", 100);
        c_excerpt_only.excerpt = "  Full excerpt body text  ".to_owned();
        let mut c_subject_only = sample_candidate("work:INBOX:21", "HR", "Policy Update", "", 200);
        c_subject_only.excerpt = "   ".to_owned();
        let candidates = vec![
            sample_candidate("work:INBOX:10", "Stripe", "Receipt #1", "Paid $49.00", 300),
            sample_candidate(
                "work:INBOX:11",
                "FedEx",
                "Package Delivered",
                "Left at front door",
                400,
            ),
            c_excerpt_only,
            c_subject_only,
        ];

        let raw = AiDailyBriefingResult {
            headline: "Daily digest".to_owned(),
            generated_at_ts: 1_740_300_000,
            window_hours: 24,
            analyzed_count: 4,
            sections: vec![
                // First BillsAndDeliveries section (e.g. from "bills")
                BriefingSection {
                    kind: BriefingSectionKind::BillsAndDeliveries,
                    title: "Bills & Receipts".to_owned(),
                    items: vec![BriefingItem {
                        message_id: MessageId::new("  work:INBOX:10  "),
                        sender_name: "Wrong".to_owned(),
                        subject: "Wrong".to_owned(),
                        summary: "   ".to_owned(), // fallback -> snippet ("Paid $49.00")
                        urgency: BriefingUrgency::Normal,
                        date_ts: 0,
                    }],
                },
                // Urgent section in between
                BriefingSection {
                    kind: BriefingSectionKind::UrgentReplies,
                    title: "Urgent Replies".to_owned(),
                    items: vec![
                        BriefingItem {
                            message_id: MessageId::new("work:INBOX:20"),
                            sender_name: String::new(),
                            subject: String::new(),
                            summary: "".to_owned(), // fallback -> excerpt
                            urgency: BriefingUrgency::High,
                            date_ts: 0,
                        },
                        // Same email already seen in BillsAndDeliveries -> globally deduplicated!
                        BriefingItem {
                            message_id: MessageId::new("work:INBOX:10"),
                            sender_name: String::new(),
                            subject: String::new(),
                            summary: "Duplicate across sections".to_owned(),
                            urgency: BriefingUrgency::High,
                            date_ts: 0,
                        },
                    ],
                },
                // Second BillsAndDeliveries section (e.g. from "deliveries") -> must merge into first!
                BriefingSection {
                    kind: BriefingSectionKind::BillsAndDeliveries,
                    title: "Deliveries".to_owned(),
                    items: vec![
                        BriefingItem {
                            message_id: MessageId::new("work:INBOX:11\n"),
                            sender_name: String::new(),
                            subject: String::new(),
                            summary: "Package arrived".to_owned(),
                            urgency: BriefingUrgency::Low,
                            date_ts: 0,
                        },
                        BriefingItem {
                            message_id: MessageId::new("work:INBOX:21"),
                            sender_name: String::new(),
                            subject: String::new(),
                            summary: "  ".to_owned(), // fallback -> subject
                            urgency: BriefingUrgency::Normal,
                            date_ts: 0,
                        },
                    ],
                },
            ],
        };

        let sanitized = sanitize_briefing_result(raw, &candidates);
        assert_eq!(
            sanitized.sections.len(),
            2,
            "duplicate kinds should merge: {:?}",
            sanitized.sections
        );
        // Preserves first-seen order and first-seen title
        assert_eq!(
            sanitized.sections[0].kind,
            BriefingSectionKind::BillsAndDeliveries
        );
        assert_eq!(sanitized.sections[0].title, "Bills & Receipts");
        assert_eq!(sanitized.sections[0].items.len(), 3);
        assert_eq!(
            sanitized.sections[0].items[0].message_id.as_str(),
            "work:INBOX:10"
        );
        assert_eq!(sanitized.sections[0].items[0].summary, "Paid $49.00");
        assert_eq!(
            sanitized.sections[0].items[1].message_id.as_str(),
            "work:INBOX:11"
        );
        assert_eq!(sanitized.sections[0].items[1].summary, "Package arrived");
        assert_eq!(
            sanitized.sections[0].items[2].message_id.as_str(),
            "work:INBOX:21"
        );
        assert_eq!(sanitized.sections[0].items[2].summary, "Policy Update");

        assert_eq!(
            sanitized.sections[1].kind,
            BriefingSectionKind::UrgentReplies
        );
        assert_eq!(sanitized.sections[1].items.len(), 1);
        assert_eq!(
            sanitized.sections[1].items[0].message_id.as_str(),
            "work:INBOX:20"
        );
        assert_eq!(
            sanitized.sections[1].items[0].summary,
            "Full excerpt body text"
        );
    }

    #[test]
    fn sanitize_ask_citations_preserves_order_dedups_and_strips_hallucinations() {
        let candidates = vec![
            sample_candidate("m1", "Alice", "Subject 1", "Snippet 1", 100),
            sample_candidate("m2", "Bob", "Subject 2", "Snippet 2", 200),
        ];

        let cited = vec![
            "m2".to_owned(),
            "hallucinated".to_owned(),
            "m1".to_owned(),
            "m2".to_owned(),
            "M1".to_owned(), // case-sensitive mismatch -> stripped
        ];

        let out = sanitize_ask_citations(&cited, &candidates);
        assert_eq!(out.len(), 2);
        assert_eq!(out[0].message_id, MessageId::new("m2"));
        assert_eq!(out[0].sender_name, "Bob");
        assert_eq!(out[0].subject, "Subject 2");
        assert_eq!(out[0].snippet, "Snippet 2");
        assert_eq!(out[0].date_ts, 200);
        assert_eq!(out[1].message_id, MessageId::new("m1"));
        assert_eq!(out[1].sender_name, "Alice");
    }
}
