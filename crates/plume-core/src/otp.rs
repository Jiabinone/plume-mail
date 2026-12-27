use regex::Regex;
use serde::{Deserialize, Serialize};
use std::sync::LazyLock;

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct ExtractedOtp {
    pub code: String,
    pub service: Option<String>,
    pub expires_hint: Option<String>,
    pub confidence: f32,
}

static KEYWORDS_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(
        r"(?i)(验证码|动态码|校验码|安全码|登录码|确认码|一次性密码|一次性代码|verification\s*code|security\s*code|sign[- ]?in\s*code|login\s*code|one[- ]?time\s*(?:pass)?code|passcode|auth(?:entication)?\s*code|confirm(?:ation)?\s*code|\botp\b|\b2fa\b)",
    )
    .expect("valid keyword regex")
});

static EXPLICIT_LABEL_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(
        r"(?i)(?:验证码|动态码|校验码|安全码|登录码|verification\s*code|security\s*code|sign[- ]?in\s*code|login\s*code|one[- ]?time\s*(?:pass)?code|passcode|confirmation\s*code|\botp\b)\s*(?:为|是|:|：|is|—|-)?\s*[\[【(《「*]?\s*([A-Z0-9]{4,8}|[0-9]{3}[- ][0-9]{3})\b",
    )
    .expect("valid explicit label regex")
});

static REVERSE_CN_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(
        r"([0-9]{4,8})\s*(?:是您的|为您的|是你的|为你的)?\s*(?:验证码|动态码|校验码|安全码|登录码)",
    )
    .expect("valid reverse cn regex")
});

static STANDALONE_NUM_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(r"(?m)^\s*([0-9]{4,8}|[0-9]{3}[- ][0-9]{3})\s*$").expect("valid standalone regex")
});

static ANY_DIGIT_CODE_RE: LazyLock<Regex> =
    LazyLock::new(|| Regex::new(r"\b([0-9]{4,8})\b").expect("valid digit code regex"));

static EXPIRES_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(r"(?i)(\d+\s*(?:分钟|小时|minutes?|mins?|hours?))").expect("valid expires regex")
});

static NEGATIVE_CONTEXT_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(r"(?i)(invoice|receipt|order\s*#|order\s*number|tracking\s*number|账单|发票|订单号|运单号|快递单号|subtotal|total\s*due)")
        .expect("valid negative regex")
});

pub fn extract_verification_code(
    sender_display: &str,
    subject: &str,
    text_body: &str,
) -> Option<ExtractedOtp> {
    let combined = format!("{subject}\n{text_body}");
    if !KEYWORDS_RE.is_match(&combined) {
        return None;
    }

    // If the email looks strongly like an invoice/receipt and doesn't have an explicit OTP label, skip.
    let has_explicit = EXPLICIT_LABEL_RE.is_match(&combined) || REVERSE_CN_RE.is_match(&combined);
    if NEGATIVE_CONTEXT_RE.is_match(&combined) && !has_explicit {
        return None;
    }

    let service = infer_service_name(sender_display, subject);
    let expires_hint = EXPIRES_RE
        .captures(&combined)
        .and_then(|c| c.get(1))
        .map(|m| m.as_str().trim().to_owned());

    // 1. Explicit labeled pattern (highest precision)
    for cap in EXPLICIT_LABEL_RE.captures_iter(&combined) {
        if let Some(m) = cap.get(1) {
            let normalized = normalize_code(m.as_str());
            if is_plausible_code(&normalized, &combined, m.start()) {
                return Some(ExtractedOtp {
                    code: normalized,
                    service,
                    expires_hint,
                    confidence: 0.96,
                });
            }
        }
    }

    // 2. Reverse Chinese pattern ("482910 是您的验证码")
    for cap in REVERSE_CN_RE.captures_iter(&combined) {
        if let Some(m) = cap.get(1) {
            let normalized = normalize_code(m.as_str());
            if is_plausible_code(&normalized, &combined, m.start()) {
                return Some(ExtractedOtp {
                    code: normalized,
                    service,
                    expires_hint,
                    confidence: 0.94,
                });
            }
        }
    }

    // 3. Standalone code on its own line in body (very common in HTML-to-text OTP emails)
    for cap in STANDALONE_NUM_RE.captures_iter(text_body) {
        if let Some(m) = cap.get(1) {
            let normalized = normalize_code(m.as_str());
            if is_plausible_code(&normalized, text_body, m.start()) {
                return Some(ExtractedOtp {
                    code: normalized,
                    service,
                    expires_hint,
                    confidence: 0.88,
                });
            }
        }
    }

    // 4. Digit code near a keyword (within 120 bytes)
    let keyword_spans: Vec<(usize, usize)> = KEYWORDS_RE
        .find_iter(&combined)
        .map(|m| (m.start(), m.end()))
        .collect();
    for cap in ANY_DIGIT_CODE_RE.captures_iter(&combined) {
        if let Some(m) = cap.get(1) {
            let near = keyword_spans
                .iter()
                .any(|&(ks, ke)| m.start().abs_diff(ke) <= 120 || ks.abs_diff(m.end()) <= 120);
            if !near {
                continue;
            }
            let normalized = normalize_code(m.as_str());
            if is_plausible_code(&normalized, &combined, m.start()) {
                return Some(ExtractedOtp {
                    code: normalized,
                    service,
                    expires_hint,
                    confidence: 0.80,
                });
            }
        }
    }

    None
}

fn normalize_code(raw: &str) -> String {
    raw.chars()
        .filter(|c| c.is_ascii_alphanumeric())
        .collect::<String>()
}

fn is_plausible_code(code: &str, full_text: &str, byte_pos: usize) -> bool {
    if !(4..=8).contains(&code.len()) {
        return false;
    }
    // Must contain at least one digit (avoids matching English words like "code" or "your")
    if !code.chars().any(|c| c.is_ascii_digit()) {
        return false;
    }
    // Reject years 1990..=2039
    if code.len() == 4
        && let Ok(num) = code.parse::<u32>()
        && (1990..=2039).contains(&num)
    {
        return false;
    }
    // Check immediate prefix for currency / hex color / order #
    let prefix_start = full_text[..byte_pos]
        .char_indices()
        .rev()
        .nth(2)
        .map(|(i, _)| i)
        .unwrap_or(0);
    let prefix = &full_text[prefix_start..byte_pos];
    !(prefix.ends_with('#')
        || prefix.ends_with('$')
        || prefix.ends_with('¥')
        || prefix.ends_with('€')
        || prefix.ends_with('.'))
}

fn infer_service_name(sender_display: &str, subject: &str) -> Option<String> {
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
    if let Some(domain) = clean.rsplit('@').next()
        && let Some(label) = domain.split('.').next()
        && !label.is_empty()
    {
        let mut chars = label.chars();
        if let Some(first) = chars.next() {
            return Some(format!("{}{}", first.to_uppercase(), chars.as_str()));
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
    fn rejects_false_positives_and_non_otp_emails() {
        let negatives = vec![
            (
                "Stripe",
                "Your invoice #202612 is ready",
                "Total due: $49.00 on 2026-12-27.",
            ),
            (
                "GitHub",
                "Weekly digest",
                "In 2026 you made 1420 commits across 12 repositories.",
            ),
            (
                "JD.com",
                "订单确认通知",
                "您的订单号 98273192 已发货，实付金额 ¥299.00。",
            ),
            (
                "Design Newsletter",
                "Color palette tips",
                "Try using #345678 and #123456 for dark mode.",
            ),
            (
                "Acme Billing",
                "Receipt for payment",
                "Invoice 884210 paid. Confirmation of your 2026 subscription.",
            ),
            (
                "HR",
                "Meeting tomorrow",
                "Let's meet in room 4021 at 14:30.",
            ),
        ];

        for (sender, subject, body) in negatives {
            let res = extract_verification_code(sender, subject, body);
            assert!(res.is_none(), "unexpected OTP {res:?} for {subject}");
        }
    }
}
