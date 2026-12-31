use regex::Regex;
use serde::{Deserialize, Serialize};
use std::collections::HashMap;
use std::sync::LazyLock;

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct ExtractedOtp {
    pub code: String,
    pub service: Option<String>,
    pub expires_hint: Option<String>,
    pub confidence: f32,
}

#[derive(Debug, Clone, Copy)]
pub struct OtpExtractionInput<'a> {
    pub from_addr: &'a str,
    pub from_name: Option<&'a str>,
    pub subject: &'a str,
    pub text_body: &'a str,
    pub html_body: Option<&'a str>,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct OtpExtractionOutcome {
    pub extracted: Option<ExtractedOtp>,
    /// Email-level authentication/verification intent score in `[0.0, 1.0]`.
    pub intent_score: f32,
    /// Highest candidate score observed in `[0.0, 1.0]` (even if below local accept threshold).
    pub best_candidate_score: f32,
    /// True when local extraction did not reach high-confidence acceptance, yet the email
    /// sits in the ambiguous gray zone and an optional async AI fallback is warranted.
    pub needs_ai_fallback: bool,
}

// ---------- Layer 1: HTML & Text Normalization Regexes ----------

static HTML_HEAD_RE: LazyLock<Regex> =
    LazyLock::new(|| Regex::new(r"(?is)<head\b[^>]*>.*?</head>").expect("valid head regex"));

static HTML_STYLE_RE: LazyLock<Regex> =
    LazyLock::new(|| Regex::new(r"(?is)<style\b[^>]*>.*?</style>").expect("valid style regex"));

static HTML_SCRIPT_RE: LazyLock<Regex> =
    LazyLock::new(|| Regex::new(r"(?is)<script\b[^>]*>.*?</script>").expect("valid script regex"));

static HTML_COMMENT_RE: LazyLock<Regex> =
    LazyLock::new(|| Regex::new(r"(?s)<!--.*?-->").expect("valid comment regex"));

static HTML_HIDDEN_ELEM_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(
        r#"(?is)<(div|span|p|td|table)\b[^>]*\bstyle\s*=\s*["'][^"']*(?:display\s*:\s*none|visibility\s*:\s*hidden|opacity\s*:\s*0(?:\s*;|\s*$|[^.\d])|font-size\s*:\s*0(?:px|pt|em|rem)?(?:\s*;|\s*$)|max-height\s*:\s*0(?:px|pt|em|rem)?(?:\s*;|\s*$))[^"']*["'][^>]*>.*?</(div|span|p|td|table)>"#,
    )
    .expect("valid hidden elem regex")
});

static HTML_LEAF_BLOCK_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(
        r"(?is)<(td|div|p|span|strong|b|code|h1|h2|h3|font)\b([^>]*)>([^<]{1,40})</(?:td|div|p|span|strong|b|code|h1|h2|h3|font)>",
    )
    .expect("valid leaf block regex")
});

static HTML_SINGLE_CELL_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(
        r"(?is)<(td|span|div)\b[^>]*>(?:\s*<(?:strong|b|span|p|font)\b[^>]*>)?\s*([A-Z0-9])\s*(?:</(?:strong|b|span|p|font)>\s*)?</(?:td|span|div)>",
    )
    .expect("valid single cell regex")
});

static HTML_FONT_SIZE_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(r"(?i)font-size\s*:\s*(\d+(?:\.\d+)?)\s*(px|pt|em|rem)").expect("valid font-size re")
});

static HTML_BOLD_STYLE_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(r"(?i)font-weight\s*:\s*(?:bold|bolder|[6-9]00)").expect("valid bold style re")
});

static HTML_MONO_STYLE_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(r"(?i)font-family\s*:[^;]*(?:mono|courier|consolas|menlo|sfmono)")
        .expect("valid mono style re")
});

static HTML_LETTER_SPACING_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(r"(?i)letter-spacing\s*:\s*(?:[1-9]\d*(?:\.\d+)?|0?\.[1-9]\d*)(?:px|pt|em|rem)")
        .expect("valid letter-spacing re")
});

static HTML_BOXED_STYLE_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(r"(?i)(?:text-align\s*:\s*center|border(?:-radius)?\s*:|background(?:-color)?\s*:)")
        .expect("valid boxed style re")
});

static HTML_BLOCK_BREAK_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(r"(?i)</?(?:br|p|div|tr|li|h[1-6]|table|section|article|header|footer)\b[^>]*>")
        .expect("valid block break re")
});

static HTML_CELL_SEP_RE: LazyLock<Regex> =
    LazyLock::new(|| Regex::new(r"(?i)</t[dh]\s*>").expect("valid cell sep re"));

static HTML_ANY_TAG_RE: LazyLock<Regex> =
    LazyLock::new(|| Regex::new(r"(?s)<[^>]*>").expect("valid any tag re"));

static HTML_NUM_ENTITY_RE: LazyLock<Regex> =
    LazyLock::new(|| Regex::new(r"&#(?:x([0-9a-fA-F]+)|(\d+));").expect("valid num entity re"));

// ---------- Layer 2: Intent & Candidate Regexes ----------

static CN_OTP_COMPOUND_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(
        r"(?i)(?:验证|安全|登录|登入|动态|校验|确认|一次性|临时|身份|重置|通行|授权|激活|短信|邮箱|二次|双重|双因素|找回|绑定).{0,4}(?:代码|验证码|动态码|校验码|安全码|登录码|确认码|通行码|激活码|口令|密码|码|pin)",
    )
    .expect("valid cn compound regex")
});

static EN_OTP_COMPOUND_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(
        r"(?i)\b(?:verif(?:y|ication)|secur(?:ity|e)|sign[- ]?in|log[- ]?in|auth(?:entication)?|confirm(?:ation)?|one[- ]?time|temporary|single[- ]?use|2fa|mfa|two[- ]?factor|multi[- ]?factor|recovery|activation|identity|account|device)\b(?:\s+\w+){0,2}\s+\b(?:code|passcode|pin|otp|password|number|digits?)\b",
    )
    .expect("valid en compound regex")
});

static DIRECT_OTP_KEYWORDS_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(
        r"(?i)(?:\b(?:otp|passcode|2fa|mfa)\b|verification\s*code|security\s*code|sign[- ]?in\s*code|login\s*code|one[- ]?time\s*(?:pass)?code|auth(?:entication)?\s*code|confirm(?:ation)?\s*code|your\s+code\s+is|enter\s+(?:this|the)\s+code|use\s+(?:this|the\s+following)\s+(?:security\s+|verification\s+)?code)",
    )
    .expect("valid direct otp regex")
});

static MULTILINGUAL_OTP_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(
        r"(?i)(認証コード|確認コード|セキュリティコード|ワンタイムパスワード|パスコード|인증\s*번호|보안\s*코드|확인\s*코드|일회용\s*비밀번호|Sicherheitscode|Bestätigungscode|Verifizierungscode|Einmalcode|code\s+de\s+(?:vérification|sécurité|connexion|confirmation)|código\s+de\s+(?:verificación|seguridad|acceso|confirmación|verificação|segurança)|codice\s+di\s+(?:verifica|sicurezza|conferma)|код\s+(?:подтверждения|безопасности|доступа))",
    )
    .expect("valid multilingual otp regex")
});

static ACTION_EXPIRY_CUE_RE: LazyLock<Regex> = LazyLock::new(|| {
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

static NEGATIVE_CONTEXT_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(
        r"(?i)(invoice|receipt|order\s*#|order\s*number|tracking\s*number|shipment|delivered|subtotal|total\s*due|账单|发票|订单号|运单号|快递单号|授权成功|授权撤销|消费提醒|扣款成功|尾号)",
    )
    .expect("valid negative context regex")
});

static EXPLICIT_LABEL_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(
        r#"(?i)(?:(?:验证|安全|登录|登入|动态|校验|确认|一次性|临时|身份|重置|通行|激活)?(?:代码|验证码|动态码|校验码|安全码|登录码|确认码|通行码|激活码|口令|码)|verification\s*code|security\s*code|sign[- ]?in\s*code|login\s*code|one[- ]?time\s*(?:pass)?code|passcode|confirmation\s*code|authentication\s*code|access\s*code|your\s+code|\botp\b|\bpin\b|認証コード|確認コード|セキュリティコード|인증\s*번호|보안\s*코드|Sicherheitscode|Bestätigungscode|code\s+de\s+(?:vérification|sécurité|connexion)|código\s+de\s+(?:verificación|seguridad|acceso|confirmación)|codice\s+di\s+(?:verifica|sicurezza)|код\s+(?:подтверждения|безопасности))[ \t]*(?:为|是|is|lautet|es|est|è)?[ \t]*(?::|：|=|—|-)?[ \t]*[\[【(《「*`"']?[ \t]*(?:G-)?([A-Z0-9]{4,8}|[0-9]{3}[- ][0-9]{3}|[0-9]{4}[- ][0-9]{4})\b"#,
    )
    .expect("valid explicit label regex")
});

static REVERSE_LABEL_RE: LazyLock<Regex> = LazyLock::new(|| {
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

static EXPIRES_RE: LazyLock<Regex> = LazyLock::new(|| {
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

static PROMINENT_CODE_TEXT_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(r"^(?:G-)?([0-9]{4,8}|[0-9]{3}[- ][0-9]{3}|[0-9]{4}[- ][0-9]{4}|[A-Z0-9]{6,8})$")
        .expect("valid prominent code text regex")
});

static PLAUSIBLE_TOKEN_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(r"\b(?:[0-9]{4,8}|[0-9]{3}[- ][0-9]{3}|[A-Z0-9]{6,8})\b")
        .expect("valid plausible token regex")
});

// ---------- Public API ----------

pub fn extract_verification_code(
    sender_display: &str,
    subject: &str,
    text_body: &str,
) -> Option<ExtractedOtp> {
    let (from_addr, from_name) = if sender_display.contains('@') {
        (sender_display, None)
    } else {
        ("", Some(sender_display))
    };
    extract_verification_code_rich(&OtpExtractionInput {
        from_addr,
        from_name,
        subject,
        text_body,
        html_body: None,
    })
    .extracted
}

pub fn has_security_otp_intent(
    subject: &str,
    text_body: &str,
    html_body: Option<&str>,
    from_addr: &str,
) -> bool {
    let norm_subject = normalize_text(subject);
    let norm_body = extract_plain_text_for_otp(text_body, html_body);
    let combined = format!("{norm_subject}\n{norm_body}");

    if CN_OTP_COMPOUND_RE.is_match(&combined)
        || EN_OTP_COMPOUND_RE.is_match(&combined)
        || DIRECT_OTP_KEYWORDS_RE.is_match(&combined)
        || MULTILINGUAL_OTP_RE.is_match(&combined)
    {
        // Exclude pure transactional/card-auth notifications that don't actually carry an explicit OTP label
        let has_explicit =
            EXPLICIT_LABEL_RE.is_match(&combined) || REVERSE_LABEL_RE.is_match(&combined);
        if NEGATIVE_CONTEXT_RE.is_match(&combined) && !has_explicit {
            return false;
        }
        return true;
    }

    let sender_strong = has_strong_security_sender(from_addr);
    sender_strong && ACTION_EXPIRY_CUE_RE.is_match(&combined)
}

pub fn extract_plain_text_for_otp(text_body: &str, html_body: Option<&str>) -> String {
    let norm_text = normalize_text(text_body);
    let html_plain = html_body.map(|h| extract_html_signals(h).plain_text);
    match html_plain {
        Some(hp) if !hp.trim().is_empty() => {
            if norm_text.trim().is_empty() {
                hp
            } else if norm_text.chars().count() < 320
                && hp.chars().count() > norm_text.chars().count() + 60
            {
                // Likely truncated preview (e.g., Graph body_preview) — prefer full HTML plain text
                hp
            } else {
                format!("{norm_text}\n{hp}")
            }
        }
        _ => norm_text,
    }
}

pub fn extract_verification_code_rich(input: &OtpExtractionInput<'_>) -> OtpExtractionOutcome {
    let norm_subject = normalize_text(input.subject);
    let norm_text = normalize_text(input.text_body);
    let html_signals = input.html_body.map(extract_html_signals);

    let mut body_sources: Vec<String> = Vec::new();
    if !norm_text.trim().is_empty() {
        body_sources.push(norm_text.clone());
    }
    if let Some(ref hs) = html_signals
        && !hs.plain_text.trim().is_empty()
        && hs.plain_text.trim() != norm_text.trim()
    {
        body_sources.push(hs.plain_text.clone());
    }
    let combined_body = body_sources.join("\n\n");
    let combined = format!("{norm_subject}\n{combined_body}");

    let has_explicit_anywhere =
        EXPLICIT_LABEL_RE.is_match(&combined) || REVERSE_LABEL_RE.is_match(&combined);
    let has_negative_context = NEGATIVE_CONTEXT_RE.is_match(&combined);

    let intent_score = compute_intent_score(
        &norm_subject,
        &combined_body,
        input.from_addr,
        has_explicit_anywhere,
        has_negative_context,
    );

    // Collect HTML visual prominence map (normalized code -> max bonus)
    let mut html_visual_bonuses: HashMap<String, (f32, bool)> = HashMap::new();
    if let Some(ref hs) = html_signals {
        for pc in &hs.prominent_codes {
            let entry = html_visual_bonuses
                .entry(pc.normalized_code.clone())
                .or_insert((0.0, false));
            if pc.visual_bonus > entry.0 {
                entry.0 = pc.visual_bonus;
            }
            entry.1 |= pc.is_split_cell;
        }
    }

    // Extract & score candidates across subject + body sources
    let mut best_scores: HashMap<String, CandidateScore> = HashMap::new();

    // Scan combined (subject + body)
    collect_candidates_from_text(
        &combined,
        norm_subject.len(),
        &html_visual_bonuses,
        &mut best_scores,
    );

    // Also inject any HTML prominent/split-cell codes directly in case plain text lacked context
    for (code, &(visual_bonus, is_split_cell)) in &html_visual_bonuses {
        if !is_basic_plausible_code(code) {
            continue;
        }
        let base = if is_split_cell { 0.50 } else { 0.36 };
        let len_bonus = length_prior(code);
        let score = (base + visual_bonus.min(0.32) + len_bonus).min(0.95);
        let entry = best_scores.entry(code.clone()).or_insert(CandidateScore {
            score: 0.0,
            explicit: false,
        });
        if score > entry.score {
            entry.score = score;
        }
    }

    // Choose globally best candidate
    let best = best_scores.into_iter().max_by(|a, b| {
        a.1.score
            .partial_cmp(&b.1.score)
            .unwrap_or(std::cmp::Ordering::Equal)
            .then_with(|| b.0.len().cmp(&a.0.len()))
    });

    let Some((best_code, best_info)) = best else {
        let has_plausible_token = PLAUSIBLE_TOKEN_RE.is_match(&combined)
            || input.html_body.is_some_and(|h| !h.trim().is_empty());
        let needs_ai_fallback =
            intent_score >= 0.32 && !has_negative_context && has_plausible_token;
        return OtpExtractionOutcome {
            extracted: None,
            intent_score,
            best_candidate_score: 0.0,
            needs_ai_fallback,
        };
    };

    let mut final_confidence = (0.45 * intent_score + 0.55 * best_info.score).clamp(0.0, 1.0);
    if best_info.explicit && intent_score >= 0.55 {
        final_confidence = (final_confidence + 0.08).min(0.98);
    }

    let vetoed_by_negative = has_negative_context && !best_info.explicit;
    let accept_locally = !vetoed_by_negative
        && final_confidence >= 0.72
        && (intent_score >= 0.30 || (best_info.score >= 0.78 && intent_score >= 0.15));

    if accept_locally {
        let sender_display = input
            .from_name
            .map(str::trim)
            .filter(|s| !s.is_empty())
            .unwrap_or(input.from_addr);
        let service = infer_service_name(sender_display, input.from_addr, &norm_subject);
        let expires_hint = EXPIRES_RE
            .captures(&combined)
            .and_then(|c| c.get(1))
            .map(|m| m.as_str().trim().to_owned());

        return OtpExtractionOutcome {
            extracted: Some(ExtractedOtp {
                code: best_code,
                service,
                expires_hint,
                confidence: final_confidence,
            }),
            intent_score,
            best_candidate_score: best_info.score,
            needs_ai_fallback: false,
        };
    }

    let needs_ai_fallback = !vetoed_by_negative
        && ((intent_score >= 0.32 && best_info.score > 0.0)
            || (0.45..0.72).contains(&final_confidence));

    OtpExtractionOutcome {
        extracted: None,
        intent_score,
        best_candidate_score: best_info.score,
        needs_ai_fallback,
    }
}

/// Strict anti-hallucination validator for Layer 3 AI-extracted OTP codes.
/// Returns the normalized code ONLY if it is structurally valid AND genuinely appears
/// as a bounded token in the email's subject, plain text, or extracted HTML text.
pub fn validate_ai_extracted_otp(raw_code: &str, input: &OtpExtractionInput<'_>) -> Option<String> {
    let trimmed = normalize_text(raw_code);
    let stripped_prefix = trimmed
        .trim()
        .strip_prefix("G-")
        .or_else(|| trimmed.trim().strip_prefix("g-"))
        .unwrap_or(trimmed.trim());
    let normalized = normalize_code(stripped_prefix);

    if !is_basic_plausible_code(&normalized) {
        return None;
    }
    if is_all_zeros(&normalized) {
        return None;
    }
    if normalized.len() == 4
        && let Ok(num) = normalized.parse::<u32>()
        && (1990..=2039).contains(&num)
    {
        return None;
    }

    let norm_subject = normalize_text(input.subject);
    let norm_body = extract_plain_text_for_otp(input.text_body, input.html_body);
    let combined = format!("{norm_subject}\n{norm_body}");

    if contains_bounded_code(&combined, &normalized) {
        return Some(normalized);
    }

    // Also check split-cell reassembled HTML codes
    if let Some(html) = input.html_body {
        let signals = extract_html_signals(html);
        if signals
            .prominent_codes
            .iter()
            .any(|pc| pc.normalized_code.eq_ignore_ascii_case(&normalized))
        {
            return Some(normalized);
        }
    }

    None
}

// ---------- Internal Helpers ----------

#[derive(Debug, Clone)]
struct HtmlProminentCode {
    normalized_code: String,
    visual_bonus: f32,
    is_split_cell: bool,
}

#[derive(Debug, Clone)]
struct HtmlSignals {
    plain_text: String,
    prominent_codes: Vec<HtmlProminentCode>,
}

#[derive(Debug, Clone, Copy)]
struct CandidateScore {
    score: f32,
    explicit: bool,
}

fn normalize_text(input: &str) -> String {
    let mut out = String::with_capacity(input.len());
    for ch in input.chars() {
        match ch {
            '\u{200B}' | '\u{200C}' | '\u{200D}' | '\u{2060}' | '\u{FEFF}' | '\u{00AD}' => {}
            '\u{00A0}' | '\u{2002}' | '\u{2003}' | '\u{2009}' => out.push(' '),
            '０'..='９' => {
                let digit = (ch as u32 - '０' as u32) as u8 + b'0';
                out.push(digit as char);
            }
            'Ａ'..='Ｚ' => {
                let letter = (ch as u32 - 'Ａ' as u32) as u8 + b'A';
                out.push(letter as char);
            }
            'ａ'..='ｚ' => {
                let letter = (ch as u32 - 'ａ' as u32) as u8 + b'a';
                out.push(letter as char);
            }
            '：' => out.push(':'),
            '－' | '–' | '—' => out.push('-'),
            _ => out.push(ch),
        }
    }
    out
}

fn decode_html_entities(input: &str) -> String {
    let basic = input
        .replace("&nbsp;", " ")
        .replace("&NBSP;", " ")
        .replace("&amp;", "&")
        .replace("&lt;", "<")
        .replace("&gt;", ">")
        .replace("&quot;", "\"")
        .replace("&#39;", "'")
        .replace("&#x27;", "'")
        .replace("&apos;", "'");

    HTML_NUM_ENTITY_RE
        .replace_all(&basic, |caps: &regex::Captures<'_>| {
            let code_point = if let Some(hex) = caps.get(1) {
                u32::from_str_radix(hex.as_str(), 16).ok()
            } else if let Some(dec) = caps.get(2) {
                dec.as_str().parse::<u32>().ok()
            } else {
                None
            };
            code_point
                .and_then(char::from_u32)
                .map(|c| c.to_string())
                .unwrap_or_else(|| caps[0].to_owned())
        })
        .into_owned()
}

fn extract_html_signals(html: &str) -> HtmlSignals {
    // 1. Remove non-visible / non-content blocks
    let cleaned = HTML_HEAD_RE.replace_all(html, " ");
    let cleaned = HTML_STYLE_RE.replace_all(&cleaned, " ");
    let cleaned = HTML_SCRIPT_RE.replace_all(&cleaned, " ");
    let cleaned = HTML_COMMENT_RE.replace_all(&cleaned, " ");
    let cleaned = HTML_HIDDEN_ELEM_RE.replace_all(&cleaned, " ");

    let mut prominent_codes: Vec<HtmlProminentCode> = Vec::new();
    let mut split_cell_lines: Vec<String> = Vec::new();

    // 2. Detect split-cell OTP runs (e.g., <td>5</td><td>2</td><td>7</td><td>6</td><td>9</td><td>5</td>)
    let mut cell_matches: Vec<(usize, usize, char)> = Vec::new();
    for cap in HTML_SINGLE_CELL_RE.captures_iter(&cleaned) {
        if let (Some(full), Some(ch_m)) = (cap.get(0), cap.get(2))
            && let Some(ch) = ch_m.as_str().chars().next()
        {
            cell_matches.push((full.start(), full.end(), ch));
        }
    }

    let mut i = 0;
    while i < cell_matches.len() {
        let mut run = String::new();
        run.push(cell_matches[i].2);
        let mut j = i + 1;
        while j < cell_matches.len() {
            let gap = &cleaned[cell_matches[j - 1].1..cell_matches[j].0];
            // Allow whitespace and simple separator tags between adjacent cells
            let stripped_gap = HTML_ANY_TAG_RE.replace_all(gap, "");
            if stripped_gap.trim().is_empty() && gap.len() <= 200 {
                run.push(cell_matches[j].2);
                j += 1;
            } else {
                break;
            }
        }
        if (4..=8).contains(&run.len()) {
            let digit_count = run.chars().filter(|c| c.is_ascii_digit()).count();
            if digit_count * 2 >= run.len() && is_basic_plausible_code(&run) {
                prominent_codes.push(HtmlProminentCode {
                    normalized_code: run.clone(),
                    visual_bonus: 0.38,
                    is_split_cell: true,
                });
                split_cell_lines.push(run);
            }
        }
        i = j;
    }

    // 3. Detect visually prominent leaf blocks
    for cap in HTML_LEAF_BLOCK_RE.captures_iter(&cleaned) {
        let tag = cap.get(1).map(|m| m.as_str()).unwrap_or("");
        let attrs = cap.get(2).map(|m| m.as_str()).unwrap_or("");
        let raw_inner = cap.get(3).map(|m| m.as_str()).unwrap_or("");
        let inner = normalize_text(&decode_html_entities(raw_inner));
        let trimmed = inner.trim();
        if trimmed.is_empty() || trimmed.len() > 16 {
            continue;
        }
        if let Some(code_cap) = PROMINENT_CODE_TEXT_RE.captures(trimmed)
            && let Some(m) = code_cap.get(1)
        {
            let normalized = normalize_code(m.as_str());
            if !is_basic_plausible_code(&normalized) {
                continue;
            }
            // For alphanumeric in HTML leaf blocks without digits dominance, require >=2 digits
            let digits = normalized.chars().filter(|c| c.is_ascii_digit()).count();
            if digits < normalized.len() && digits < 2 {
                continue;
            }

            let bonus = compute_html_visual_bonus(tag, attrs);
            if bonus >= 0.10 {
                prominent_codes.push(HtmlProminentCode {
                    normalized_code: normalized,
                    visual_bonus: bonus,
                    is_split_cell: false,
                });
            }
        }
    }

    // 4. Convert cleaned HTML to line-preserving plain text
    let with_breaks = HTML_BLOCK_BREAK_RE.replace_all(&cleaned, "\n");
    let with_cells = HTML_CELL_SEP_RE.replace_all(&with_breaks, " ");
    let stripped = HTML_ANY_TAG_RE.replace_all(&with_cells, "");
    let decoded = decode_html_entities(&stripped);
    let normalized = normalize_text(&decoded);

    let mut lines: Vec<String> = normalized
        .lines()
        .map(|l| l.split_whitespace().collect::<Vec<_>>().join(" "))
        .filter(|l| !l.is_empty())
        .collect();
    for code in split_cell_lines {
        lines.push(code);
    }

    HtmlSignals {
        plain_text: lines.join("\n"),
        prominent_codes,
    }
}

fn compute_html_visual_bonus(tag: &str, attrs: &str) -> f32 {
    let mut bonus = 0.0_f32;
    let tag_lower = tag.to_ascii_lowercase();

    // Large font
    let is_heading = matches!(tag_lower.as_str(), "h1" | "h2" | "h3");
    let has_large_font = is_heading
        || HTML_FONT_SIZE_RE.captures(attrs).is_some_and(|cap| {
            let val = cap
                .get(1)
                .and_then(|m| m.as_str().parse::<f32>().ok())
                .unwrap_or(0.0);
            let unit = cap.get(2).map(|m| m.as_str().to_ascii_lowercase());
            match unit.as_deref() {
                Some("px") => val >= 18.0,
                Some("pt") => val >= 14.0,
                Some("em") | Some("rem") => val >= 1.25,
                _ => false,
            }
        });
    if has_large_font {
        bonus += 0.22;
    }

    // Bold
    if matches!(tag_lower.as_str(), "strong" | "b") || HTML_BOLD_STYLE_RE.is_match(attrs) {
        bonus += 0.10;
    }

    // Monospace
    if tag_lower == "code" || HTML_MONO_STYLE_RE.is_match(attrs) {
        bonus += 0.14;
    }

    // Letter spacing
    if HTML_LETTER_SPACING_RE.is_match(attrs) {
        bonus += 0.18;
    }

    // Centered / boxed
    if HTML_BOXED_STYLE_RE.is_match(attrs) {
        bonus += 0.10;
    }

    bonus.min(0.42)
}

fn has_strong_security_sender(from_addr: &str) -> bool {
    let lower = from_addr.trim().to_ascii_lowercase();
    if lower.is_empty() {
        return false;
    }
    SENDER_STRONG_HINTS.iter().any(|h| lower.contains(h))
}

fn compute_intent_score(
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

fn collect_candidates_from_text(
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

fn is_basic_plausible_code(code: &str) -> bool {
    (4..=8).contains(&code.len())
        && code.chars().all(|c| c.is_ascii_alphanumeric())
        && code.chars().any(|c| c.is_ascii_digit())
}

fn is_all_zeros(code: &str) -> bool {
    !code.is_empty() && code.chars().all(|c| c == '0')
}

fn length_prior(code: &str) -> f32 {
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

fn contains_bounded_code(haystack: &str, normalized_code: &str) -> bool {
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

fn normalize_code(raw: &str) -> String {
    raw.chars()
        .filter(|c| c.is_ascii_alphanumeric())
        .collect::<String>()
}

fn infer_service_name(sender_display: &str, from_addr: &str, subject: &str) -> Option<String> {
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

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn extracts_diverse_cn_and_en_verification_codes() {
        let cases = vec![
            (
                "GitHub",
                "[GitHub] Please verify your device",
                "Verification code: 482910\nExpires in 15 minutes.",
                "482910",
                Some("GitHub"),
            ),
            (
                "Apple",
                "Verify your Apple Account",
                "Enter this verification code to continue:\n\n839201\n",
                "839201",
                Some("Apple"),
            ),
            (
                "Google",
                "Google Verification Code",
                "Your one-time passcode is 519-284. Valid for 10 minutes.",
                "519284",
                Some("Google"),
            ),
            (
                "阿里云",
                "【阿里云】登录验证码",
                "您的登录验证码为：739204，5分钟内有效，请勿泄露。",
                "739204",
                Some("阿里云"),
            ),
            (
                "微信团队",
                "安全验证",
                "620194 是您的验证码，请在10分钟内完成验证。",
                "620194",
                Some("微信团队"),
            ),
            (
                "AWS",
                "AWS Security Code",
                "Your security code is: 904812",
                "904812",
                Some("AWS"),
            ),
            (
                "Stripe",
                "Your Stripe verification code",
                "Use 741852 as your sign-in code.",
                "741852",
                Some("Stripe"),
            ),
            (
                "Linear",
                "Log in to Linear",
                "Your login code is AB4920.",
                "AB4920",
                Some("Linear"),
            ),
            (
                "Cloudflare",
                "Cloudflare 2FA",
                "Your 2FA OTP: 338190",
                "338190",
                Some("Cloudflare"),
            ),
            (
                "招商银行",
                "【招商银行】动态码通知",
                "您正在进行身份校验，动态码：552109，3分钟内有效。",
                "552109",
                Some("招商银行"),
            ),
            (
                "noreply@openai.com",
                "Your OpenAI code",
                "Enter this temporary verification code:\n\n194827\n\nValid for 20 minutes.",
                "194827",
                Some("Openai"),
            ),
            (
                "Notion",
                "Notion login code",
                "Your passcode: 602918",
                "602918",
                Some("Notion"),
            ),
        ];

        for (sender, subject, body, expected_code, expected_service) in cases {
            let res = extract_verification_code(sender, subject, body)
                .unwrap_or_else(|| panic!("expected OTP for {subject}"));
            assert_eq!(res.code, expected_code, "mismatch for {subject}");
            if let Some(svc) = expected_service {
                assert_eq!(
                    res.service.as_deref(),
                    Some(svc),
                    "service mismatch for {subject}"
                );
            }
        }
    }

    #[test]
    fn extracts_microsoft_chinese_security_code_and_ignores_zip() {
        let input = OtpExtractionInput {
            from_addr: "account-security-noreply@accountprotection.microsoft.com",
            from_name: Some("Microsoft 帐户团队"),
            subject: "个人 Microsoft 帐户安全代码",
            text_body: "Microsoft 帐户\n安全代码\n\n请对个人 Microsoft 帐户 fj**c@hotmail.com 使用以下安全代码。\n\n安全代码: 527695\n\n如果你无法识别个人 Microsoft 帐户 fj**c@hotmail.com，可单击 here，从该帐户删除你的电子邮件地址。\n\n谢谢!\nMicrosoft 帐户团队\n\n隐私声明\nMicrosoft Corporation, One Microsoft Way, Redmond, WA 98052",
            html_body: None,
        };
        let outcome = extract_verification_code_rich(&input);
        let otp = outcome.extracted.expect("expected Microsoft OTP");
        assert_eq!(otp.code, "527695");
        assert_eq!(otp.service.as_deref(), Some("Microsoft 帐户团队"));
        assert!(!outcome.needs_ai_fallback);
    }

    #[test]
    fn extracts_html_only_styled_card_and_split_cells() {
        // 1. HTML-only styled code card with hidden preheader & CSS hex colors
        let html_card = r#"
        <html><head><style>.code { color: #527695; }</style></head>
        <body>
            <div style="display:none">Preheader 111222</div>
            <p>Use this security code to sign in:</p>
            <div style="font-size: 32px; font-weight: 700; letter-spacing: 6px; text-align: center;">849201</div>
            <p>Microsoft Corporation, One Microsoft Way, Redmond, WA 98052</p>
        </body></html>
        "#;
        let out1 = extract_verification_code_rich(&OtpExtractionInput {
            from_addr: "auth@example.com",
            from_name: Some("Example"),
            subject: "Sign-in code",
            text_body: "",
            html_body: Some(html_card),
        });
        assert_eq!(out1.extracted.expect("html card otp").code, "849201");

        // 2. 6-cell HTML table OTP
        let split_cells = r#"
        <html><body>
            <p>您的登录验证代码将在 10 分钟内有效：</p>
            <table><tr>
                <td>5</td><td>2</td><td>7</td><td>6</td><td>9</td><td>5</td>
            </tr></table>
        </body></html>
        "#;
        let out2 = extract_verification_code_rich(&OtpExtractionInput {
            from_addr: "verify@service.cn",
            from_name: Some("Service"),
            subject: "登录验证代码",
            text_body: "",
            html_body: Some(split_cells),
        });
        assert_eq!(out2.extracted.expect("split cell otp").code, "527695");
    }

    #[test]
    fn extracts_google_prefixed_zero_width_and_truncated_preview() {
        // Google G-prefix
        let out_g = extract_verification_code_rich(&OtpExtractionInput {
            from_addr: "no-reply@accounts.google.com",
            from_name: Some("Google"),
            subject: "Google verification",
            text_body: "G-527695 is your Google verification code.",
            html_body: None,
        });
        assert_eq!(out_g.extracted.expect("G-prefix otp").code, "527695");

        // Zero-width space obfuscation + fullwidth colon
        let out_zw = extract_verification_code_rich(&OtpExtractionInput {
            from_addr: "security@corp.com",
            from_name: Some("Corp"),
            subject: "安全代码通知",
            text_body: "安全代码：5\u{200B}2\u{200B}7\u{200B}6\u{200B}9\u{200B}5，5分钟内有效。",
            html_body: None,
        });
        assert_eq!(out_zw.extracted.expect("zero-width otp").code, "527695");

        // Graph truncated body_preview where code only lives in html_body
        let out_graph = extract_verification_code_rich(&OtpExtractionInput {
            from_addr: "account-security-noreply@accountprotection.microsoft.com",
            from_name: Some("Microsoft"),
            subject: "个人 Microsoft 帐户安全代码",
            text_body: "请对个人 Microsoft 帐户 fj**c@hotmail.com 使用以下安全代码...",
            html_body: Some("<p>请使用以下安全代码</p><p><strong>安全代码: 618429</strong></p>"),
        });
        assert_eq!(out_graph.extracted.expect("graph html otp").code, "618429");
    }

    #[test]
    fn extracts_multilingual_verification_codes() {
        let cases = vec![
            (
                "auth@example.jp",
                "認証コードのお知らせ",
                "認証コード: 492817\n10分間有効です。",
                "492817",
            ),
            (
                "security@example.kr",
                "보안 코드 안내",
                "인증번호: 738291",
                "738291",
            ),
            (
                "security@example.de",
                "Ihr Sicherheitscode",
                "Ihr Sicherheitscode lautet: 384920",
                "384920",
            ),
            (
                "security@example.fr",
                "Votre code de vérification",
                "Code de vérification : 918273",
                "918273",
            ),
            (
                "security@example.es",
                "Tu código de seguridad",
                "Tu código de verificación es 647382",
                "647382",
            ),
        ];

        for (from_addr, subject, body, expected) in cases {
            let out = extract_verification_code_rich(&OtpExtractionInput {
                from_addr,
                from_name: None,
                subject,
                text_body: body,
                html_body: None,
            });
            assert_eq!(
                out.extracted
                    .unwrap_or_else(|| panic!("expected OTP for {subject}"))
                    .code,
                expected
            );
        }
    }

    #[test]
    fn gray_zone_triggers_ai_fallback_without_false_positive() {
        let input = OtpExtractionInput {
            from_addr: "security@unusual-service.io",
            from_name: Some("Unusual"),
            subject: "Account verification required",
            text_body: "We noticed a sign-in attempt. Please enter the secret sequence shown in the image or contact support. Expires in 10 minutes. Ref 99a8b7c6d5",
            html_body: Some("<p>Please verify your login within 10 minutes.</p>"),
        };
        let out = extract_verification_code_rich(&input);
        assert!(out.extracted.is_none());
        assert!(
            out.needs_ai_fallback,
            "expected gray-zone email to request AI fallback (intent={}, best={})",
            out.intent_score, out.best_candidate_score
        );
    }

    #[test]
    fn validate_ai_extracted_otp_prevents_hallucinations() {
        let input = OtpExtractionInput {
            from_addr: "security@example.com",
            from_name: Some("Example"),
            subject: "Login check",
            text_body: "Use 527-695 to continue. Order 987654321.",
            html_body: None,
        };
        // Valid separated token in body
        assert_eq!(
            validate_ai_extracted_otp("527695", &input).as_deref(),
            Some("527695")
        );
        // Hallucinated code not present in email
        assert!(validate_ai_extracted_otp("123456", &input).is_none());
        // Substring of a longer number (987654321) must be rejected by boundary check
        assert!(validate_ai_extracted_otp("987654", &input).is_none());
        // Year must be rejected
        let year_input = OtpExtractionInput {
            from_addr: "a@b.com",
            from_name: None,
            subject: "2026 report",
            text_body: "Year 2026",
            html_body: None,
        };
        assert!(validate_ai_extracted_otp("2026", &year_input).is_none());
    }

    #[test]
    fn rejects_false_positives_and_non_otp_emails() {
        let negatives = vec![
            (
                "billing@stripe.com",
                "Stripe",
                "Your invoice #202612 is ready",
                "Total due: $49.00 on 2026-12-27.",
                None,
            ),
            (
                "noreply@github.com",
                "GitHub",
                "Weekly digest",
                "In 2026 you made 1420 commits across 12 repositories.",
                None,
            ),
            (
                "order@jd.com",
                "JD.com",
                "订单确认通知",
                "您的订单号 98273192 已发货，实付金额 ¥299.00。",
                None,
            ),
            (
                "hello@design.io",
                "Design Newsletter",
                "Color palette tips",
                "Try using #345678 and #123456 for dark mode.",
                None,
            ),
            (
                "billing@acme.com",
                "Acme Billing",
                "Receipt for payment",
                "Invoice 884210 paid. Confirmation of your 2026 subscription.",
                None,
            ),
            (
                "hr@company.com",
                "HR",
                "Meeting tomorrow",
                "Let's meet in room 4021 at 14:30.",
                None,
            ),
            (
                "notify@worldfirst.com",
                "WorldFirst",
                "万里付卡 World Card 授权成功通知",
                "400 976 6666 尊敬的万里付卡 (WorldFirst) 用户：您尾号 2205 的万里付卡 World Card 授权成功。",
                None,
            ),
            (
                "account-security-noreply@accountprotection.microsoft.com",
                "Microsoft 帐户团队",
                "连接到 Microsoft 帐户的新应用",
                "Thunderbird 已连接到 Microsoft 帐户 fj**c@hotmail.com。如果未授予此访问权限，请访问 https://account.live.com/consent/928374 。\n\n隐私声明\nMicrosoft Corporation, One Microsoft Way, Redmond, WA 98052",
                None,
            ),
        ];

        for (from_addr, from_name, subject, body, html) in negatives {
            let res = extract_verification_code_rich(&OtpExtractionInput {
                from_addr,
                from_name: Some(from_name),
                subject,
                text_body: body,
                html_body: html,
            });
            assert!(
                res.extracted.is_none(),
                "unexpected OTP {:?} for {subject}",
                res.extracted
            );
        }
    }
}
