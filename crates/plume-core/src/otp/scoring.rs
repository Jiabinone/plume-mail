use regex::Regex;
use std::collections::HashMap;
use std::sync::LazyLock;

// ---------- Layer 2: Intent & Candidate Regexes ----------

pub(super) static CN_OTP_COMPOUND_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(
        r"(?i)(?:验证|安全|登录|登入|动态|校验|确认|一次性|临时|身份|重置|通行|授权|激活|短信|邮箱|二次|双重|双因素|找回|绑定).{0,4}(?:代码|验证码|动态码|校验码|安全码|登录码|确认码|通行码|激活码|口令|密码|码|pin)",
    )
    .expect("valid cn compound regex")
});

pub(super) static EN_OTP_COMPOUND_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(
        r"(?i)\b(?:verif(?:y|ication)|secur(?:ity|e)|sign[- ]?in|log[- ]?in|auth(?:entication)?|confirm(?:ation)?|one[- ]?time|temporary|single[- ]?use|2fa|mfa|two[- ]?factor|multi[- ]?factor|recovery|activation|identity|account|device)\b(?:\s+\w+){0,2}\s+\b(?:code|passcode|pin|otp|password|number|digits?)\b",
    )
    .expect("valid en compound regex")
});

pub(super) static DIRECT_OTP_KEYWORDS_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(
        r"(?i)(?:\b(?:otp|passcode|2fa|mfa)\b|verification\s*code|security\s*code|sign[- ]?in\s*code|login\s*code|one[- ]?time\s*(?:pass)?code|auth(?:entication)?\s*code|confirm(?:ation)?\s*code|your\s+code\s+is|enter\s+(?:this|the)\s+code|use\s+(?:this|the\s+following)\s+(?:security\s+|verification\s+)?code)",
    )
    .expect("valid direct otp regex")
});

pub(super) static MULTILINGUAL_OTP_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(
        r"(?i)(認証コード|確認コード|セキュリティコード|ワンタイムパスワード|パスコード|인증\s*번호|보안\s*코드|확인\s*코드|일회용\s*비밀번호|Sicherheitscode|Bestätigungscode|Verifizierungscode|Einmalcode|code\s+de\s+(?:vérification|sécurité|connexion|confirmation)|código\s+de\s+(?:verificación|seguridad|acceso|confirmación|verificação|segurança)|codice\s+di\s+(?:verifica|sicurezza|conferma)|код\s+(?:подтверждения|безопасности|доступа))",
    )
    .expect("valid multilingual otp regex")
});

pub(super) static ACTION_EXPIRY_CUE_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(
        r"(?i)(分钟内有效|小时内有效|请勿泄露|请勿告知|请勿转发|如非本人操作|输入以下|使用以下|expires?\s+in\s+\d+|valid\s+for\s+\d+|do\s+not\s+share|never\s+share|didn'?t\s+request|did\s+not\s+request|if\s+you\s+didn'?t|verify\s+your\s+(?:account|email|device|identity|apple|login)|enter\s+(?:this|the)\s+(?:(?:verification|security|sign[- ]?in|login|temporary|one[- ]?time)\s+)?code|enter\s+this\s+to\s+(?:verify|continue|sign\s*in|log\s*in))",
    )
    .expect("valid action expiry cue regex")
});

static SENDER_STRONG_HINTS: &[&str] = &[
    "account-security",
    "accountprotection",
    "security",
    "auth",
    "verify",
    "verification",
    "otp",
    "2fa",
    "passcode",
    "signin",
    "sign-in",
    "login",
];

pub(super) static NEGATIVE_CONTEXT_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(
        r"(?i)(invoice|receipt|order\s*#|order\s*number|tracking\s*number|shipment|delivered|subtotal|total\s*due|账单|发票|订单号|运单号|快递单号|授权成功|授权撤销|消费提醒|扣款成功|尾号)",
    )
    .expect("valid negative context regex")
});

pub(super) static EXPLICIT_LABEL_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(
        r#"(?i)(?:(?:验证|安全|登录|登入|动态|校验|确认|一次性|临时|身份|重置|通行|激活)?(?:代码|验证码|动态码|校验码|安全码|登录码|确认码|通行码|激活码|口令|码)|verification\s*code|security\s*code|sign[- ]?in\s*code|login\s*code|one[- ]?time\s*(?:pass)?code|passcode|confirmation\s*code|authentication\s*code|access\s*code|your\s+code|\botp\b|\bpin\b|認証コード|確認コード|セキュリティコード|인증\s*번호|보안\s*코드|Sicherheitscode|Bestätigungscode|code\s+de\s+(?:vérification|sécurité|connexion)|código\s+de\s+(?:verificación|seguridad|acceso|confirmación)|codice\s+di\s+(?:verifica|sicurezza)|код\s+(?:подтверждения|безопасности))[ \t]*(?:为|是|is|lautet|es|est|è)?[ \t]*(?::|：|=|—|-)?[ \t]*[\[【(《「*`"']?[ \t]*(?:G-)?([A-Z0-9]{4,8}|[0-9]{3}[- ][0-9]{3}|[0-9]{4}[- ][0-9]{4})\b"#,
    )
    .expect("valid explicit label regex")
});

pub(super) static REVERSE_LABEL_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(
        r"(?i)\b(?:G-)?([0-9]{4,8}|[0-9]{3}[- ][0-9]{3})\b[ \t]*(?:是您的|为您的|是你的|为你的|is[ \t]+your(?:[ \t]+\w+){0,2})[ \t]*(?:安全代码|验证代码|登录代码|验证码|动态码|校验码|安全码|登录码|确认码|动态口令|verification\s*code|security\s*code|sign[- ]?in\s*code|login\s*code|passcode|code)",
    )
    .expect("valid reverse label regex")
});

static STANDALONE_CODE_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(
        r"(?m)^\s*(?:G-)?([0-9]{4,8}|[0-9]{3}[- ][0-9]{3}|[0-9]{4}[- ][0-9]{4}|[A-Z0-9]{6,8})\s*$",
    )
    .expect("valid standalone code regex")
});

static PREFIXED_CODE_RE: LazyLock<Regex> =
    LazyLock::new(|| Regex::new(r"\bG-([0-9]{6})\b").expect("valid prefixed code regex"));

static SEPARATED_CODE_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(r"\b([0-9]{3}[- ][0-9]{3}|[0-9]{4}[- ][0-9]{4})\b")
        .expect("valid separated code regex")
});

static SPACED_SINGLE_DIGITS_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(r"\b([0-9](?: [0-9]){3,7})\b").expect("valid spaced single digits regex")
});

static ANY_DIGIT_CODE_RE: LazyLock<Regex> =
    LazyLock::new(|| Regex::new(r"\b([0-9]{4,8})\b").expect("valid digit code regex"));

pub(super) static EXPIRES_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(r"(?i)(\d+\s*(?:分钟|小时|minutes?|mins?|hours?))").expect("valid expires regex")
});

static URL_SPAN_RE: LazyLock<Regex> =
    LazyLock::new(|| Regex::new(r#"(?i)https?://[^\s<>"']+"#).expect("valid url span regex"));

static EMAIL_SPAN_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(r"(?i)[a-z0-9._%+\-*]+@[a-z0-9.-]+\.[a-z]{2,}").expect("valid email span regex")
});

static FOOTER_MARKER_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(
        r"(?im)(?:microsoft\s+corporation|one\s+microsoft\s+way|©\s*20\d{2}|copyright\s+20\d{2}|all\s+rights\s+reserved|privacy\s+statement|隐私声明|unsubscribe|退订|取消订阅|manage\s+your\s+preferences)",
    )
    .expect("valid footer marker regex")
});

static US_STATE_ZIP_PREFIX_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(
        r"(?:,\s*|\b)(?:AL|AK|AZ|AR|CA|CO|CT|DE|FL|GA|HI|ID|IL|IN|IA|KS|KY|LA|ME|MD|MA|MI|MN|MS|MO|MT|NE|NV|NH|NJ|NM|NY|NC|ND|OH|OK|OR|PA|RI|SC|SD|TN|TX|UT|VT|VA|WA|WV|WI|WY|DC)\s+$",
    )
    .expect("valid us state zip regex")
});

static ZIP_LABEL_PREFIX_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(r"(?i)(?:zip(?:\s*code)?|postal(?:\s*code)?|邮编|邮政编码)\s*[:：#]?\s*$")
        .expect("valid zip label prefix regex")
});

static NEGATIVE_ENTITY_PREFIX_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(
        r"(?i)(?:尾号|ending\s+in|last\s+4|order(?:\s*(?:id|no|number|#))?|invoice(?:\s*(?:id|no|number|#))?|receipt(?:\s*#)?|ticket(?:\s*#)?|case(?:\s*#)?|port|room|ext\.?|订单号?|运单号?|快递单号?|发票号?|账单号?|工单号?|房间号?|编号|会员号|卡号|账号\s*id|客服|热线|电话|tel\.?|phone)\s*[:：#]?\s*$",
    )
    .expect("valid negative entity prefix regex")
});

static BAD_SUFFIX_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(r"(?i)^\s*(?:%|px|pt|em|rem|ms|kb|mb|gb|元|美元|人民币|usd|cny|rmb)\b")
        .expect("valid bad suffix regex")
});

static PHONE_FULL_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(r"(?i)(?:\+?\d{1,3}[-.\s]?)?(?:\(\d{2,4}\)|\b(?:400|800)\b|\b\d{3,4}\b)[-.\s]\d{3,4}[-.\s]\d{3,4}\b")
        .expect("valid phone full regex")
});

static DATE_TIME_SPAN_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(r"\b\d{4}[-/年]\d{1,2}[-/月]\d{1,2}日?\b|\b\d{1,2}:\d{2}(?::\d{2})?\b")
        .expect("valid date time span regex")
});

pub(super) static PLAUSIBLE_TOKEN_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(r"\b(?:[0-9]{4,8}|[0-9]{3}[- ][0-9]{3}|[A-Z0-9]{6,8})\b")
        .expect("valid plausible token regex")
});

#[derive(Debug, Clone, Copy)]
pub(super) struct CandidateScore {
    pub(super) score: f32,
    pub(super) explicit: bool,
}

pub(super) fn has_strong_security_sender(from_addr: &str) -> bool {
    let lower = from_addr.trim().to_ascii_lowercase();
    if lower.is_empty() {
        return false;
    }
    SENDER_STRONG_HINTS.iter().any(|h| lower.contains(h))
}

pub(super) fn compute_intent_score(
    norm_subject: &str,
    norm_body: &str,
    from_addr: &str,
    has_explicit_label: bool,
    has_negative_context: bool,
) -> f32 {
    let mut score = 0.0_f32;

    let subj_strong = CN_OTP_COMPOUND_RE.is_match(norm_subject)
        || EN_OTP_COMPOUND_RE.is_match(norm_subject)
        || DIRECT_OTP_KEYWORDS_RE.is_match(norm_subject)
        || MULTILINGUAL_OTP_RE.is_match(norm_subject);
    let body_strong = CN_OTP_COMPOUND_RE.is_match(norm_body)
        || EN_OTP_COMPOUND_RE.is_match(norm_body)
        || DIRECT_OTP_KEYWORDS_RE.is_match(norm_body)
        || MULTILINGUAL_OTP_RE.is_match(norm_body);

    if subj_strong {
        score += 0.58;
    }
    if body_strong {
        score += 0.56;
    }
    if has_explicit_label {
        score += 0.25;
    }

    let combined = format!("{norm_subject}\n{norm_body}");
    if ACTION_EXPIRY_CUE_RE.is_match(&combined) {
        score += 0.18;
    }

    let from_lower = from_addr.trim().to_ascii_lowercase();
    if has_strong_security_sender(&from_lower) {
        score += 0.18;
    } else if from_lower.contains("noreply") || from_lower.contains("no-reply") {
        score += 0.05;
    }

    if has_negative_context && !has_explicit_label {
        score -= 0.45;
    }

    score.clamp(0.0, 1.0)
}

pub(super) fn collect_candidates_from_text(
    text: &str,
    subject_len: usize,
    html_visual_bonuses: &HashMap<String, (f32, bool)>,
    best_scores: &mut HashMap<String, CandidateScore>,
) {
    let masked_spans = collect_masked_spans(text);
    let footer_start = detect_footer_start(text, subject_len);
    let keyword_spans = collect_keyword_spans(text);
    let expiry_spans: Vec<(usize, usize)> = EXPIRES_RE
        .find_iter(text)
        .map(|m| (m.start(), m.end()))
        .collect();

    let mut record = |raw: &str, start: usize, end: usize, base: f32, explicit: bool| {
        if is_inside_any_span(start, end, &masked_spans) {
            return;
        }
        let normalized = normalize_code(raw);
        if !is_basic_plausible_code(&normalized) {
            return;
        }
        if is_disqualified_occurrence(&normalized, text, start, end, explicit) {
            return;
        }

        let mut score = base + length_prior(&normalized);

        // HTML visual highlight bonus
        if let Some(&(vis_bonus, _)) = html_visual_bonuses.get(&normalized) {
            score += vis_bonus.min(0.30);
        }

        // Proximity to OTP keywords
        let min_kw_dist = keyword_spans
            .iter()
            .map(|&(ks, ke)| {
                if start >= ke {
                    start - ke
                } else {
                    ks.saturating_sub(end)
                }
            })
            .min();
        if let Some(dist) = min_kw_dist {
            if dist <= 60 {
                score += 0.16;
            } else if dist <= 160 {
                score += 0.10;
            } else if dist <= 300 {
                score += 0.04;
            }
        }

        // Proximity to expiry hint
        if expiry_spans
            .iter()
            .any(|&(es, ee)| start.abs_diff(ee) <= 220 || es.abs_diff(end) <= 220)
        {
            score += 0.08;
        }

        // Subject bonus (when keyword is present)
        if start < subject_len && !keyword_spans.is_empty() {
            score += 0.10;
        }

        // Early body position bonus
        let body_len = text.len().saturating_sub(subject_len);
        if body_len > 0 && start >= subject_len {
            let rel_pos = (start - subject_len) as f32 / body_len as f32;
            if rel_pos <= 0.55 {
                score += 0.06;
            }
        }

        // Footer penalty
        if let Some(fs) = footer_start
            && start >= fs
        {
            score -= 0.45;
        }

        // Unlabelled alphanumeric penalty
        let is_all_digits = normalized.chars().all(|c| c.is_ascii_digit());
        if !is_all_digits && !explicit && !html_visual_bonuses.contains_key(&normalized) {
            score -= 0.30;
        }

        let clamped = score.clamp(0.0, 1.0);
        let entry = best_scores.entry(normalized).or_insert(CandidateScore {
            score: 0.0,
            explicit: false,
        });
        if clamped > entry.score {
            entry.score = clamped;
        }
        entry.explicit |= explicit;
    };

    // Pattern A: Explicit forward & reverse labeled codes
    for cap in EXPLICIT_LABEL_RE.captures_iter(text) {
        if let Some(m) = cap.get(1) {
            let raw = m.as_str();
            if is_valid_alphanumeric_code(raw) {
                record(raw, m.start(), m.end(), 0.62, true);
            }
        }
    }
    for cap in REVERSE_LABEL_RE.captures_iter(text) {
        if let Some(m) = cap.get(1) {
            record(m.as_str(), m.start(), m.end(), 0.60, true);
        }
    }

    // Pattern B: Standalone line in body
    let body_slice = &text[subject_len..];
    for cap in STANDALONE_CODE_RE.captures_iter(body_slice) {
        if let Some(m) = cap.get(1) {
            let raw = m.as_str();
            let norm = normalize_code(raw);
            let digits = norm.chars().filter(|c| c.is_ascii_digit()).count();
            // Standalone alphanumeric must be all-uppercase with >=2 digits
            if digits == norm.len() || (digits >= 2 && raw.chars().all(|c| !c.is_ascii_lowercase()))
            {
                record(
                    raw,
                    subject_len + m.start(),
                    subject_len + m.end(),
                    0.46,
                    false,
                );
            }
        }
    }

    // Pattern C: Prefixed Google-style codes (G-527695)
    for cap in PREFIXED_CODE_RE.captures_iter(text) {
        if let Some(m) = cap.get(1) {
            record(m.as_str(), m.start(), m.end(), 0.54, true);
        }
    }

    // Pattern D: Separated digit codes (519-284, 519 284, 1234-5678)
    for cap in SEPARATED_CODE_RE.captures_iter(text) {
        if let Some(m) = cap.get(1) {
            record(m.as_str(), m.start(), m.end(), 0.24, false);
        }
    }

    // Pattern E: Spaced single digits (5 2 7 6 9 5)
    for cap in SPACED_SINGLE_DIGITS_RE.captures_iter(text) {
        if let Some(m) = cap.get(1) {
            record(m.as_str(), m.start(), m.end(), 0.34, false);
        }
    }

    // Pattern F: General digit codes
    for cap in ANY_DIGIT_CODE_RE.captures_iter(text) {
        if let Some(m) = cap.get(1) {
            record(m.as_str(), m.start(), m.end(), 0.18, false);
        }
    }
}

fn collect_masked_spans(text: &str) -> Vec<(usize, usize)> {
    let mut spans: Vec<(usize, usize)> = Vec::new();
    for m in URL_SPAN_RE.find_iter(text) {
        spans.push((m.start(), m.end()));
    }
    for m in EMAIL_SPAN_RE.find_iter(text) {
        spans.push((m.start(), m.end()));
    }
    for m in PHONE_FULL_RE.find_iter(text) {
        spans.push((m.start(), m.end()));
    }
    for m in DATE_TIME_SPAN_RE.find_iter(text) {
        spans.push((m.start(), m.end()));
    }
    spans
}

fn is_inside_any_span(start: usize, end: usize, spans: &[(usize, usize)]) -> bool {
    spans
        .iter()
        .any(|&(s, e)| start < e && end > s && start >= s && end <= e)
}

fn detect_footer_start(text: &str, subject_len: usize) -> Option<usize> {
    let body = &text[subject_len..];
    FOOTER_MARKER_RE.find(body).map(|m| subject_len + m.start())
}

fn collect_keyword_spans(text: &str) -> Vec<(usize, usize)> {
    let mut spans = Vec::new();
    for m in CN_OTP_COMPOUND_RE.find_iter(text) {
        spans.push((m.start(), m.end()));
    }
    for m in EN_OTP_COMPOUND_RE.find_iter(text) {
        spans.push((m.start(), m.end()));
    }
    for m in DIRECT_OTP_KEYWORDS_RE.find_iter(text) {
        spans.push((m.start(), m.end()));
    }
    for m in MULTILINGUAL_OTP_RE.find_iter(text) {
        spans.push((m.start(), m.end()));
    }
    spans
}

fn is_valid_alphanumeric_code(raw: &str) -> bool {
    let norm = normalize_code(raw);
    if !is_basic_plausible_code(&norm) {
        return false;
    }
    if norm.chars().all(|c| c.is_ascii_digit()) {
        return true;
    }
    // Reject mixed-case normal words; require uppercase ASCII + at least 1 digit
    !raw.chars().any(|c| c.is_ascii_lowercase())
}

pub(super) fn is_basic_plausible_code(code: &str) -> bool {
    (4..=8).contains(&code.len())
        && code.chars().all(|c| c.is_ascii_alphanumeric())
        && code.chars().any(|c| c.is_ascii_digit())
}

pub(super) fn is_all_zeros(code: &str) -> bool {
    !code.is_empty() && code.chars().all(|c| c == '0')
}

pub(super) fn length_prior(code: &str) -> f32 {
    match code.len() {
        6 => 0.10,
        4 | 8 => 0.05,
        5 | 7 => 0.03,
        _ => 0.0,
    }
}

fn is_disqualified_occurrence(
    normalized: &str,
    full_text: &str,
    start: usize,
    end: usize,
    explicit: bool,
) -> bool {
    // Reject years 1990..=2039 on non-explicit matches
    if !explicit
        && normalized.len() == 4
        && let Ok(num) = normalized.parse::<u32>()
        && (1990..=2039).contains(&num)
    {
        return true;
    }

    // Immediate prefix characters (currency, hex color, decimal, international phone)
    let prefix_short_start = full_text[..start]
        .char_indices()
        .rev()
        .nth(2)
        .map(|(i, _)| i)
        .unwrap_or(0);
    let prefix_short = &full_text[prefix_short_start..start];
    if prefix_short.ends_with('#')
        || prefix_short.ends_with('$')
        || prefix_short.ends_with('¥')
        || prefix_short.ends_with('€')
        || prefix_short.ends_with('£')
        || prefix_short.ends_with('.')
        || prefix_short.ends_with('+')
    {
        return true;
    }

    // Immediate suffix (units, currency)
    let suffix_end = full_text[end..]
        .char_indices()
        .nth(12)
        .map(|(i, _)| end + i)
        .unwrap_or(full_text.len());
    let suffix = &full_text[end..suffix_end];
    if BAD_SUFFIX_RE.is_match(suffix) {
        return true;
    }

    // Longer prefix window (up to 32 chars) for postal codes & negative entity labels
    let prefix_long_start = full_text[..start]
        .char_indices()
        .rev()
        .nth(32)
        .map(|(i, _)| i)
        .unwrap_or(0);
    let prefix_long = &full_text[prefix_long_start..start];

    // US State + 5-digit ZIP (e.g., "Redmond, WA 98052")
    if normalized.len() == 5
        && normalized.chars().all(|c| c.is_ascii_digit())
        && (US_STATE_ZIP_PREFIX_RE.is_match(prefix_long)
            || ZIP_LABEL_PREFIX_RE.is_match(prefix_long))
    {
        return true;
    }
    if ZIP_LABEL_PREFIX_RE.is_match(prefix_long) {
        return true;
    }

    // Negative entity labels (order, invoice, card last-4, phone, room, etc.)
    if !explicit && NEGATIVE_ENTITY_PREFIX_RE.is_match(prefix_long) {
        return true;
    }

    // Adjacent digit groups forming a phone / long account number (>= 9 digits across - or space)
    if !explicit && normalized.chars().all(|c| c.is_ascii_digit()) {
        let mut total_digits = normalized.len();
        let trimmed_prev = full_text[prefix_long_start..start].trim_end();
        if let Some(prev_without_sep) = trimmed_prev
            .strip_suffix('-')
            .or_else(|| trimmed_prev.strip_suffix(' '))
        {
            let prev_digits = prev_without_sep
                .chars()
                .rev()
                .take_while(|c| c.is_ascii_digit())
                .count();
            if prev_digits >= 3 {
                total_digits += prev_digits;
            }
        }
        let next_str = &full_text[end..suffix_end];
        if let Some(rest) = next_str
            .strip_prefix('-')
            .or_else(|| next_str.strip_prefix(' '))
        {
            let next_digits = rest.chars().take_while(|c| c.is_ascii_digit()).count();
            if next_digits >= 3 {
                total_digits += next_digits;
            }
        }
        if total_digits >= 9 {
            return true;
        }
    }

    false
}

pub(super) fn contains_bounded_code(haystack: &str, normalized_code: &str) -> bool {
    let hay_chars: Vec<char> = haystack.chars().collect();
    let needle_chars: Vec<char> = normalized_code
        .chars()
        .map(|c| c.to_ascii_uppercase())
        .collect();
    if needle_chars.is_empty() {
        return false;
    }

    for start in 0..hay_chars.len() {
        if !hay_chars[start].to_ascii_uppercase().eq(&needle_chars[0]) {
            continue;
        }
        // Left boundary: must not be preceded by an alphanumeric char (except `G-` prefix)
        if start > 0 && hay_chars[start - 1].is_ascii_alphanumeric() {
            continue;
        }
        let mut hi = start;
        let mut ni = 0;
        let mut valid = true;
        while ni < needle_chars.len() {
            if hi >= hay_chars.len() {
                valid = false;
                break;
            }
            let hc = hay_chars[hi].to_ascii_uppercase();
            if hc == needle_chars[ni] {
                hi += 1;
                ni += 1;
            } else if ni > 0 && matches!(hay_chars[hi], ' ' | '-') {
                // Allow single space or hyphen separator between digits (e.g., 527-695 or 5 2 7 6 9 5)
                hi += 1;
            } else {
                valid = false;
                break;
            }
        }
        if valid {
            // Right boundary: must not be followed by an alphanumeric char
            if hi < hay_chars.len() && hay_chars[hi].is_ascii_alphanumeric() {
                continue;
            }
            return true;
        }
    }
    false
}

pub(super) fn normalize_code(raw: &str) -> String {
    raw.chars()
        .filter(|c| c.is_ascii_alphanumeric())
        .collect::<String>()
}

pub(super) fn infer_service_name(
    sender_display: &str,
    from_addr: &str,
    subject: &str,
) -> Option<String> {
    // Check Chinese bracketed signature 【阿里云】 or [GitHub]
    if let Some(start) = subject.find('【')
        && let Some(end) = subject[start + '【'.len_utf8()..].find('】')
    {
        let s = subject[start + '【'.len_utf8()..start + '【'.len_utf8() + end].trim();
        if !s.is_empty() {
            return Some(s.to_owned());
        }
    }
    if let Some(start) = subject.find('[')
        && let Some(end) = subject[start + 1..].find(']')
    {
        let s = subject[start + 1..start + 1 + end].trim();
        if !s.is_empty() && s.len() <= 24 {
            return Some(s.to_owned());
        }
    }
    let clean = sender_display.trim();
    if !clean.is_empty() && !clean.contains('@') {
        return Some(clean.to_owned());
    }
    let addr_source = if !from_addr.trim().is_empty() {
        from_addr.trim()
    } else {
        clean
    };
    if let Some(domain) = addr_source.rsplit('@').next() {
        let parts: Vec<&str> = domain.split('.').filter(|p| !p.is_empty()).collect();
        // Use registrable-like domain label (e.g., accountprotection.microsoft.com -> Microsoft)
        let label = if parts.len() >= 2 {
            parts[parts.len() - 2]
        } else {
            parts.first().copied().unwrap_or("")
        };
        if !label.is_empty() {
            let mut chars = label.chars();
            if let Some(first) = chars.next() {
                return Some(format!("{}{}", first.to_uppercase(), chars.as_str()));
            }
        }
    }
    None
}
