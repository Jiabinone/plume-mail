use plume_core::{AccountConfig, AccountId, MessageSummary, StructuredSearchQuery, parse_utc_date};

pub(crate) fn resolve_matching_account_ids(
    configs: &[AccountConfig],
    filter: &str,
) -> Vec<AccountId> {
    let needle = filter.trim();
    if needle.is_empty() {
        return Vec::new();
    }
    let needle_lower = needle.to_lowercase();
    configs
        .iter()
        .filter(|cfg| {
            cfg.id.as_str().eq_ignore_ascii_case(needle)
                || cfg.email.address.eq_ignore_ascii_case(needle)
                || cfg.display_name.to_lowercase() == needle_lower
        })
        .map(|cfg| cfg.id.clone())
        .collect()
}

/// Checks whether a candidate [`MessageSummary`] satisfies all structured filters in
/// `query`. Used to post-filter remote search candidates so structured operators remain
/// consistent between local and remote search modes.
pub(crate) fn summary_matches_structured_query(
    summary: &MessageSummary,
    query: &StructuredSearchQuery,
    allowed_accounts: Option<&[AccountId]>,
) -> bool {
    if let Some(allowed) = allowed_accounts
        && !allowed.iter().any(|id| id == &summary.account_id)
    {
        return false;
    }

    for sender in &query.from {
        let needle = sender.to_ascii_lowercase();
        let addr_match = summary.from.address.to_ascii_lowercase().contains(&needle);
        let name_match = summary
            .from
            .name
            .as_deref()
            .is_some_and(|n| n.to_ascii_lowercase().contains(&needle));
        if !addr_match && !name_match {
            return false;
        }
    }

    for recipient in &query.to {
        let needle = recipient.to_ascii_lowercase();
        let any_to = summary.to.iter().any(|addr| {
            addr.address.to_ascii_lowercase().contains(&needle)
                || addr
                    .name
                    .as_deref()
                    .is_some_and(|n| n.to_ascii_lowercase().contains(&needle))
        });
        if !any_to {
            return false;
        }
    }

    if let Some(has_att) = query.has_attachment
        && summary.has_attachments != has_att
    {
        return false;
    }

    if let Some(is_read) = query.is_read
        && summary.is_read != is_read
    {
        return false;
    }

    if let Some(is_starred) = query.is_starred
        && summary.is_starred != is_starred
    {
        return false;
    }

    if let Some(is_vip) = query.is_vip
        && summary.is_vip != is_vip
    {
        return false;
    }

    if let Some(is_pinned) = query.is_pinned
        && summary.is_pinned != is_pinned
    {
        return false;
    }

    if let Some(is_muted) = query.is_muted
        && summary.is_muted != is_muted
    {
        return false;
    }

    if let Some(category) = query.category
        && summary.category != category
    {
        return false;
    }

    for req_label in &query.labels {
        let needle = req_label.to_lowercase();
        let matched = summary
            .labels
            .iter()
            .any(|lbl| lbl.name.to_lowercase() == needle || lbl.id.to_lowercase() == needle);
        if !matched {
            return false;
        }
    }

    if let Some(after_ts) = query.after_ts
        && summary.date_ts < after_ts
    {
        return false;
    }

    if let Some(before_ts) = query.before_ts
        && summary.date_ts > before_ts
    {
        return false;
    }

    true
}

pub(super) fn current_utc_date_string() -> String {
    let d = time::OffsetDateTime::now_utc().date();
    format!("{:04}-{:02}-{:02}", d.year(), u8::from(d.month()), d.day())
}

pub(super) fn shift_utc_date_days(base_date: &str, delta_days: i64) -> Option<String> {
    let (_, start_ts, _) = parse_utc_date(base_date)?;
    let shifted_ts = start_ts.checked_add(delta_days.checked_mul(86_400)?)?;
    let dt = time::OffsetDateTime::from_unix_timestamp(shifted_ts).ok()?;
    let d = dt.date();
    Some(format!(
        "{:04}-{:02}-{:02}",
        d.year(),
        u8::from(d.month()),
        d.day()
    ))
}

pub(super) fn first_day_of_utc_month(base_date: &str) -> Option<String> {
    let (canonical, _, _) = parse_utc_date(base_date)?;
    let ym = canonical.get(..7)?;
    Some(format!("{ym}-01"))
}

pub(super) fn contains_ascii_word(haystack_lower: &str, word: &str) -> bool {
    let bytes = haystack_lower.as_bytes();
    let wlen = word.len();
    let mut start = 0;
    while let Some(rel) = haystack_lower[start..].find(word) {
        let pos = start + rel;
        let before_ok = pos == 0 || !bytes[pos - 1].is_ascii_alphanumeric();
        let after_pos = pos + wlen;
        let after_ok = after_pos >= bytes.len() || !bytes[after_pos].is_ascii_alphanumeric();
        if before_ok && after_ok {
            return true;
        }
        start = pos + 1;
    }
    false
}

pub(super) fn find_ascii_phrase_positions(haystack_lower: &str, phrase_lower: &str) -> Vec<usize> {
    let mut positions = Vec::new();
    if phrase_lower.is_empty() {
        return positions;
    }
    let bytes = haystack_lower.as_bytes();
    let plen = phrase_lower.len();
    let mut start = 0;
    while let Some(rel) = haystack_lower[start..].find(phrase_lower) {
        let pos = start + rel;
        let before_ok = pos == 0 || !bytes[pos - 1].is_ascii_alphanumeric();
        let after_pos = pos + plen;
        let after_ok = after_pos >= bytes.len() || !bytes[after_pos].is_ascii_alphanumeric();
        if before_ok && after_ok {
            positions.push(pos);
        }
        start = pos + 1;
    }
    positions
}

pub(super) fn is_preceded_by_sender_or_recipient_cue(lower: &str, pos: usize) -> bool {
    let before = lower[..pos].trim_end();
    if before.is_empty() {
        return false;
    }
    for cue in ["sent to", "from", "to"] {
        if let Some(rest) = before.strip_suffix(cue)
            && (rest.is_empty() || !rest.as_bytes()[rest.len() - 1].is_ascii_alphanumeric())
        {
            return true;
        }
    }
    for zh_cue in ["来自", "发送给", "发给", "寄给", "收件人", "收件人为"] {
        if before.ends_with(zh_cue) {
            return true;
        }
    }
    false
}

pub(super) fn has_local_account_cue(lower: &str, pos: usize, len: usize) -> bool {
    let before = lower[..pos].trim_end();
    let after = lower[pos + len..].trim_start();

    for pre in ["in", "account", "mailbox", "inbox", "账号", "账户", "邮箱"] {
        if let Some(rest) = before.strip_suffix(pre)
            && (!pre.is_ascii()
                || rest.is_empty()
                || !rest.as_bytes()[rest.len() - 1].is_ascii_alphanumeric())
        {
            return true;
        }
    }
    for post in [
        "account", "mailbox", "inbox", "里", "中", "账号", "账户", "邮箱",
    ] {
        if let Some(rest) = after.strip_prefix(post)
            && (!post.is_ascii() || rest.is_empty() || !rest.as_bytes()[0].is_ascii_alphanumeric())
        {
            return true;
        }
    }
    false
}

pub(super) fn extract_sender_after_from_en(trimmed: &str, lower: &str) -> Option<String> {
    let stop_words = [
        "last",
        "this",
        "yesterday",
        "today",
        "with",
        "in",
        "about",
        "on",
        "before",
        "after",
        "and",
        "or",
        "the",
        "my",
        "all",
        "emails",
        "email",
        "mail",
        "mails",
        "messages",
    ];
    let mut start = 0;
    while let Some(rel) = lower[start..].find("from ") {
        let pos = start + rel;
        let before_ok = pos == 0 || !lower.as_bytes()[pos - 1].is_ascii_alphanumeric();
        if before_ok {
            let tail_orig = trimmed[pos + 5..].trim_start();
            let raw_tok = tail_orig
                .split(|c: char| c.is_whitespace() || matches!(c, ',' | ';' | '?' | '!' | ')'))
                .next()
                .unwrap_or("")
                .trim_matches(|c: char| c == '"' || c == '\'' || c == '.');
            let tok_lower = raw_tok.to_ascii_lowercase();
            if !raw_tok.is_empty() && !stop_words.contains(&tok_lower.as_str()) {
                return Some(raw_tok.to_owned());
            }
        }
        start = pos + 5;
    }
    None
}

pub(super) fn extract_recipient_after_to_en(trimmed: &str, lower: &str) -> Option<String> {
    let stop_words = [
        "read",
        "reply",
        "check",
        "do",
        "be",
        "the",
        "my",
        "a",
        "an",
        "this",
        "that",
        "all",
        "find",
        "show",
        "get",
        "me",
        "last",
        "yesterday",
        "today",
        "with",
        "in",
        "about",
        "emails",
        "email",
        "mail",
        "mails",
        "messages",
    ];
    for prefix in ["sent to ", "to "] {
        let mut start = 0;
        while let Some(rel) = lower[start..].find(prefix) {
            let pos = start + rel;
            let before_ok = pos == 0 || !lower.as_bytes()[pos - 1].is_ascii_alphanumeric();
            if before_ok {
                let tail_orig = trimmed[pos + prefix.len()..].trim_start();
                let raw_tok = tail_orig
                    .split(|c: char| c.is_whitespace() || matches!(c, ',' | ';' | '?' | '!' | ')'))
                    .next()
                    .unwrap_or("")
                    .trim_matches(|c: char| c == '"' || c == '\'' || c == '.');
                let tok_lower = raw_tok.to_ascii_lowercase();
                if !raw_tok.is_empty() && !stop_words.contains(&tok_lower.as_str()) {
                    return Some(raw_tok.to_owned());
                }
            }
            start = pos + prefix.len();
        }
    }
    None
}

fn trim_zh_entity_tail(raw: &str) -> String {
    let stop_markers = [
        "的",
        "发来",
        "发送",
        "发给",
        "寄给",
        "未读",
        "已读",
        "星标",
        "标星",
        "加星",
        "带附件",
        "有附件",
        "含附件",
        "附件",
        "邮件",
        "合同",
        "发票",
        "账单",
        "验证码",
        "上周",
        "今天",
        "昨天",
        "本月",
        "上个月",
        "促销",
        "推广",
        "广告",
        "订阅",
        "简报",
        "主要",
        "更新",
        "动态",
        "里",
        "中",
    ];
    let trimmed = raw
        .trim_start_matches(|c: char| c.is_whitespace() || matches!(c, ':' | '：' | '"' | '\''))
        .trim();
    if trimmed.is_empty() {
        return String::new();
    }
    // If it starts with an ASCII token (like an email or English name), take up to whitespace/delimiter.
    if trimmed.as_bytes()[0].is_ascii() {
        let tok = trimmed
            .split(|c: char| {
                c.is_whitespace()
                    || matches!(c, ',' | ';' | '，' | '。' | '、' | '?' | '!' | ')' | '）')
                    || !c.is_ascii()
            })
            .next()
            .unwrap_or("")
            .trim_matches(|c: char| c == '"' || c == '\'' || c == '.');
        return tok.to_owned();
    }
    // Otherwise slice up to the earliest punctuation/whitespace or ZH stop marker.
    let mut end = trimmed.len();
    for (idx, ch) in trimmed.char_indices() {
        if ch.is_whitespace()
            || matches!(ch, ',' | ';' | '，' | '。' | '、' | '?' | '!' | ')' | '）')
        {
            end = end.min(idx);
            break;
        }
    }
    for marker in stop_markers {
        if let Some(idx) = trimmed[..end].find(marker) {
            end = end.min(idx);
        }
    }
    trimmed[..end].trim().to_owned()
}

pub(super) fn extract_recipient_zh(trimmed: &str) -> Option<String> {
    for prefix in ["发送给", "发给", "寄给", "收件人为", "收件人"] {
        if let Some(pos) = trimmed.find(prefix) {
            let candidate = trim_zh_entity_tail(&trimmed[pos + prefix.len()..]);
            if !candidate.is_empty() {
                return Some(candidate);
            }
        }
    }
    None
}

pub(super) fn extract_sender_zh(trimmed: &str) -> Option<String> {
    if let Some(pos) = trimmed.find("来自") {
        let candidate = trim_zh_entity_tail(&trimmed[pos + "来自".len()..]);
        if !candidate.is_empty() {
            return Some(candidate);
        }
    }
    None
}

pub(super) fn extract_leftover_keywords(
    trimmed: &str,
    consumed_entities: &[String],
    existing_terms: &[String],
) -> Vec<String> {
    let mut residual = trimmed.to_owned();

    // Remove consumed entity strings case-insensitively (longest first).
    let mut sorted_entities: Vec<&String> = consumed_entities.iter().collect();
    sorted_entities.sort_by_key(|s| std::cmp::Reverse(s.len()));
    for ent in sorted_entities {
        if ent.is_empty() {
            continue;
        }
        let ent_lower = ent.to_lowercase();
        while let Some(pos) = residual.to_lowercase().find(&ent_lower) {
            // Only remove ASCII entities at ASCII word boundaries.
            if ent.is_ascii() {
                let r_bytes = residual.as_bytes();
                let before_ok = pos == 0 || !r_bytes[pos - 1].is_ascii_alphanumeric();
                let after_pos = pos + ent.len();
                let after_ok =
                    after_pos >= r_bytes.len() || !r_bytes[after_pos].is_ascii_alphanumeric();
                if !(before_ok && after_ok) {
                    break;
                }
            }
            let end = pos + ent.len();
            if residual.is_char_boundary(pos) && residual.is_char_boundary(end) {
                residual.replace_range(pos..end, " ");
            } else {
                break;
            }
        }
    }

    // Remove multi-word EN date/filter phrases first.
    for phrase in [
        "last 30 days",
        "past 30 days",
        "last 7 days",
        "past 7 days",
        "last week",
        "past week",
        "this month",
        "last month",
        "sent to",
    ] {
        let mut r_lower = residual.to_ascii_lowercase();
        while let Some(pos) = r_lower.find(phrase) {
            let end = pos + phrase.len();
            if residual.is_char_boundary(pos) && residual.is_char_boundary(end) {
                residual.replace_range(pos..end, " ");
                r_lower = residual.to_ascii_lowercase();
            } else {
                break;
            }
        }
    }

    // Remove known ZH filter/connector phrases.
    for zh_phrase in [
        "最近一周",
        "过去一周",
        "最近30天",
        "近30天",
        "最近7天",
        "近7天",
        "上个月",
        "上周",
        "本月",
        "今天",
        "昨天",
        "未读",
        "已读",
        "星标",
        "标星",
        "加星",
        "带附件",
        "有附件",
        "含附件",
        "附件",
        "促销",
        "推广",
        "广告",
        "订阅",
        "简报",
        "资讯",
        "主要",
        "聚焦",
        "动态",
        "更新",
        "发来的",
        "发来",
        "发送给",
        "发给",
        "寄给",
        "来自",
        "收件人为",
        "收件人",
        "账号",
        "账户",
        "邮箱",
        "邮件",
        "信息",
        "消息",
        "里面",
        "里的",
        "关于",
        "有关",
        "包含",
        "帮我",
        "查找",
        "搜索",
        "列出",
        "所有",
        "全部",
        "里",
        "中",
        "的",
    ] {
        residual = residual.replace(zh_phrase, " ");
    }

    let en_stopwords = [
        "unread",
        "read",
        "starred",
        "flagged",
        "attachment",
        "attachments",
        "attached",
        "promotion",
        "promotions",
        "promo",
        "ads",
        "newsletter",
        "newsletters",
        "primary",
        "updates",
        "update",
        "today",
        "yesterday",
        "account",
        "mailbox",
        "inbox",
        "sent",
        "from",
        "to",
        "with",
        "without",
        "in",
        "on",
        "at",
        "of",
        "for",
        "about",
        "regarding",
        "mentioning",
        "containing",
        "by",
        "my",
        "the",
        "a",
        "an",
        "all",
        "any",
        "and",
        "or",
        "is",
        "are",
        "be",
        "has",
        "have",
        "emails",
        "email",
        "mail",
        "mails",
        "messages",
        "message",
        "files",
        "file",
        "please",
        "show",
        "find",
        "search",
        "list",
        "get",
        "me",
    ];

    let mut out = Vec::new();
    for raw_tok in residual.split(|c: char| {
        c.is_whitespace()
            || matches!(
                c,
                ',' | ';' | '?' | '!' | '(' | ')' | '[' | ']' | '，' | '。' | '、' | '（' | '）'
            )
    }) {
        let tok = raw_tok.trim_matches(|c: char| c == '"' || c == '\'' || c == '.');
        if tok.is_empty() {
            continue;
        }
        let tok_lower = tok.to_ascii_lowercase();
        if en_stopwords.contains(&tok_lower.as_str()) {
            continue;
        }
        // Skip single-character stray tokens.
        if tok.chars().count() < 2 {
            continue;
        }
        if existing_terms
            .iter()
            .chain(out.iter())
            .any(|t| t.eq_ignore_ascii_case(tok))
        {
            continue;
        }
        out.push(tok.to_owned());
    }
    out
}
