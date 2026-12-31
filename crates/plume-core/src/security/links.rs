use regex::Regex;
use std::collections::{BTreeSet, HashSet};
use std::sync::LazyLock;
use url::Url;

use super::MismatchedLink;

pub(super) static EMBEDDED_EMAIL_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(r"(?i)\b([a-z0-9._%+\-]+@[a-z0-9.\-]+\.[a-z]{2,})\b")
        .expect("valid embedded email regex")
});

static ANCHOR_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(r#"(?is)<a\b((?:[^>"']|"[^"]*"|'[^']*')*)>(.*?)</a>"#).expect("valid anchor regex")
});

static HREF_ATTR_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(r#"(?i)\bhref\s*=\s*"\s*(https?://[^"]+?)\s*""#).expect("valid href attr regex")
});

static BLOCK_BREAK_TAG_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(r"(?is)(?:<br\b[^>]*>|</(?:p|div|li|tr|td)\b[^>]*>)")
        .expect("valid block break tag regex")
});

static HTML_TAG_RE: LazyLock<Regex> =
    LazyLock::new(|| Regex::new(r"(?s)<[^>]+>").expect("valid html tag regex"));

pub(super) fn strip_zero_width(input: &str) -> String {
    input
        .chars()
        .filter(|&c| {
            !matches!(
                c,
                '\u{200B}'..='\u{200D}' | '\u{2060}' | '\u{FEFF}' | '\u{00AD}'
            )
        })
        .collect()
}

static BARE_DOMAIN_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(r"(?i)^([a-z0-9](?:[a-z0-9\-]*[a-z0-9])?(?:\.[a-z0-9](?:[a-z0-9\-]*[a-z0-9])?)*\.[a-z]{2,})(?::\d+)?(?:[/?#].*)?$")
        .expect("valid bare domain regex")
});

pub(super) const MULTIPART_PUBLIC_SUFFIXES: &[&str] = &[
    "com.cn", "org.cn", "net.cn", "gov.cn", "edu.cn", "co.uk", "org.uk", "ac.uk", "co.jp",
    "com.au", "com.hk", "com.tw",
];

pub(super) const FREEMAIL_DOMAINS: &[&str] = &[
    "gmail.com",
    "googlemail.com",
    "yahoo.com",
    "outlook.com",
    "hotmail.com",
    "live.com",
    "icloud.com",
    "me.com",
    "qq.com",
    "163.com",
    "126.com",
    "sina.com",
    "foxmail.com",
    "proton.me",
    "protonmail.com",
    "aol.com",
    "yandex.com",
    "mail.ru",
    "gmx.com",
];

pub(super) struct BrandRule {
    pub(super) display_label: &'static str,
    pub(super) ascii_tokens: &'static [&'static str],
    pub(super) cjk_tokens: &'static [&'static str],
    pub(super) allowed_domains: &'static [&'static str],
}

pub(super) const BRAND_RULES: &[BrandRule] = &[
    BrandRule {
        display_label: "PayPal",
        ascii_tokens: &["paypal"],
        cjk_tokens: &[],
        allowed_domains: &["paypal.com", "paypal.me"],
    },
    BrandRule {
        display_label: "Apple",
        ascii_tokens: &["apple"],
        cjk_tokens: &[],
        allowed_domains: &["apple.com", "icloud.com", "me.com"],
    },
    BrandRule {
        display_label: "Microsoft",
        ascii_tokens: &["microsoft"],
        cjk_tokens: &[],
        allowed_domains: &[
            "microsoft.com",
            "outlook.com",
            "live.com",
            "office.com",
            "office365.com",
            "msn.com",
        ],
    },
    BrandRule {
        display_label: "Google",
        ascii_tokens: &["google"],
        cjk_tokens: &[],
        allowed_domains: &["google.com", "gmail.com", "googlemail.com", "youtube.com"],
    },
    BrandRule {
        display_label: "GitHub",
        ascii_tokens: &["github"],
        cjk_tokens: &[],
        allowed_domains: &["github.com", "github.io"],
    },
    BrandRule {
        display_label: "Stripe",
        ascii_tokens: &["stripe"],
        cjk_tokens: &[],
        allowed_domains: &["stripe.com"],
    },
    BrandRule {
        display_label: "Amazon",
        ascii_tokens: &["amazon"],
        cjk_tokens: &[],
        allowed_domains: &[
            "amazon.com",
            "amazon.co.uk",
            "amazon.co.jp",
            "amazon.de",
            "amazon.cn",
            "amazonaws.com",
        ],
    },
    BrandRule {
        display_label: "Alipay",
        ascii_tokens: &["alipay"],
        cjk_tokens: &["支付宝"],
        allowed_domains: &["alipay.com", "antgroup.com", "antfin.com"],
    },
    BrandRule {
        display_label: "WeChat Pay",
        ascii_tokens: &["wechat pay"],
        cjk_tokens: &["微信支付"],
        allowed_domains: &["qq.com", "wechat.com", "tencent.com", "tenpay.com"],
    },
    BrandRule {
        display_label: "Aliyun",
        ascii_tokens: &["aliyun"],
        cjk_tokens: &["阿里云"],
        allowed_domains: &[
            "aliyun.com",
            "alibabacloud.com",
            "alibaba.com",
            "alibaba-inc.com",
        ],
    },
    BrandRule {
        display_label: "CMB",
        ascii_tokens: &["cmb"],
        cjk_tokens: &["招商银行"],
        allowed_domains: &["cmbchina.com"],
    },
    BrandRule {
        display_label: "ICBC",
        ascii_tokens: &["icbc"],
        cjk_tokens: &["工商银行"],
        allowed_domains: &["icbc.com.cn"],
    },
    BrandRule {
        display_label: "Bank of China",
        ascii_tokens: &["bank of china"],
        cjk_tokens: &["中国银行"],
        allowed_domains: &["boc.cn", "bankofchina.com"],
    },
    BrandRule {
        display_label: "DHL",
        ascii_tokens: &["dhl"],
        cjk_tokens: &[],
        allowed_domains: &["dhl.com", "dhl.de"],
    },
    BrandRule {
        display_label: "FedEx",
        ascii_tokens: &["fedex"],
        cjk_tokens: &[],
        allowed_domains: &["fedex.com"],
    },
];

/// Unquotes an RFC 5322 quoted-string display name (`"..."`), unescaping `\"` and `\\`.
fn unquote_display_name(raw: &str) -> Option<String> {
    let trimmed = raw.trim();
    if trimmed.is_empty() {
        return None;
    }
    let unquoted = if trimmed.len() >= 2 && trimmed.starts_with('"') && trimmed.ends_with('"') {
        let inner = &trimmed[1..trimmed.len() - 1];
        let mut out = String::with_capacity(inner.len());
        let mut escaped = false;
        for ch in inner.chars() {
            if escaped {
                out.push(ch);
                escaped = false;
            } else if ch == '\\' {
                escaped = true;
            } else {
                out.push(ch);
            }
        }
        if escaped {
            out.push('\\');
        }
        out
    } else {
        trimmed.to_owned()
    };
    let final_trimmed = unquoted.trim();
    if final_trimmed.is_empty() {
        None
    } else {
        Some(final_trimmed.to_owned())
    }
}

/// Quote-aware RFC 5322 mailbox parser returning `(display_name, normalized_address)`.
///
/// Skips double-quoted strings (`"..."`, honoring `\"` and `\\` escapes) when locating `<addr>`,
/// preventing smuggled angle brackets such as `"<ceo@acme.com>" <attacker@gmail.com>` from
/// hijacking the parsed email address.
pub fn parse_mailbox(raw: &str) -> (Option<String>, Option<String>) {
    let trimmed = raw.trim();
    if trimmed.is_empty() {
        return (None, None);
    }

    let mut in_quotes = false;
    let mut escaped = false;
    let mut open_angle: Option<usize> = None;
    let mut best_angle: Option<(usize, &str)> = None;

    for (idx, ch) in trimmed.char_indices() {
        if escaped {
            escaped = false;
            continue;
        }
        if in_quotes && ch == '\\' {
            escaped = true;
            continue;
        }
        if ch == '"' {
            in_quotes = !in_quotes;
            continue;
        }
        if !in_quotes {
            if ch == '<' {
                open_angle = Some(idx);
            } else if ch == '>'
                && let Some(start) = open_angle.take()
            {
                let inner = trimmed[start + 1..idx].trim();
                if inner.contains('@') {
                    best_angle = Some((start, inner));
                }
            }
        }
    }

    if let Some((angle_start, inner_addr)) = best_angle {
        let display_name = unquote_display_name(&trimmed[..angle_start]);
        return (display_name, Some(inner_addr.to_lowercase()));
    }

    if trimmed.contains('@') && !trimmed.contains(char::is_whitespace) {
        return (
            None,
            Some(
                trimmed
                    .trim_matches(|c| c == '"' || c == '\'')
                    .to_lowercase(),
            ),
        );
    }

    if let Some(caps) = EMBEDDED_EMAIL_RE.captures(trimmed) {
        return (None, Some(caps[1].to_lowercase()));
    }

    (None, None)
}

/// Extracts and normalizes a bare email address from a raw header value such as
/// `"Support <support@example.com>"` or `"support@example.com"`.
pub fn normalize_email_address(raw: &str) -> Option<String> {
    parse_mailbox(raw).1
}

pub(super) fn email_domain(addr: &str) -> Option<String> {
    let (_, domain) = addr.trim().rsplit_once('@')?;
    let clean = domain
        .trim()
        .trim_end_matches('.')
        .trim_end_matches('>')
        .to_lowercase();
    if clean.is_empty() { None } else { Some(clean) }
}

/// Computes the registrable domain (eTLD+1) for a hostname with awareness of common
/// multi-part public suffixes such as `.com.cn` and `.co.uk`.
pub fn registrable_domain(host: &str) -> String {
    let clean = host.trim().trim_end_matches('.').to_lowercase();
    let labels: Vec<&str> = clean.split('.').filter(|s| !s.is_empty()).collect();
    if labels.len() <= 2 {
        return labels.join(".");
    }
    let last_two = format!("{}.{}", labels[labels.len() - 2], labels[labels.len() - 1]);
    if MULTIPART_PUBLIC_SUFFIXES.contains(&last_two.as_str()) {
        labels[labels.len() - 3..].join(".")
    } else {
        last_two
    }
}

pub(super) fn domain_matches_suffix(host: &str, allowed_suffix: &str) -> bool {
    let h = host.trim().trim_end_matches('.').to_lowercase();
    let s = allowed_suffix.trim().trim_end_matches('.').to_lowercase();
    h == s || h.ends_with(&format!(".{s}"))
}

pub(super) fn contains_ascii_word_phrase(haystack_lower: &str, phrase: &str) -> bool {
    let bytes = haystack_lower.as_bytes();
    let mut search_start = 0;
    while let Some(pos) = haystack_lower[search_start..].find(phrase) {
        let abs_start = search_start + pos;
        let abs_end = abs_start + phrase.len();
        let before_ok = abs_start == 0 || !bytes[abs_start - 1].is_ascii_alphanumeric();
        let after_ok = abs_end == bytes.len() || !bytes[abs_end].is_ascii_alphanumeric();
        if before_ok && after_ok {
            return true;
        }
        search_start = abs_start + 1;
    }
    false
}

fn is_latin(ch: char) -> bool {
    ch.is_ascii_alphabetic() || ('\u{00C0}'..='\u{024F}').contains(&ch)
}

fn is_cyrillic(ch: char) -> bool {
    ('\u{0400}'..='\u{052F}').contains(&ch)
}

fn is_greek(ch: char) -> bool {
    ('\u{0370}'..='\u{03FF}').contains(&ch) || ('\u{1F00}'..='\u{1FFF}').contains(&ch)
}

/// Returns `true` if `host` uses Punycode (`xn--`), IDNA-encodes to Punycode (`xn--`),
/// or mixes Latin with Cyrillic or Greek characters (within a label or across labels, such
/// as whole-script Cyrillic `аррӏе.com`).
pub fn is_punycode_or_homograph_host(host: &str) -> bool {
    let clean = host.trim().trim_end_matches('.');
    if clean.is_empty() {
        return false;
    }

    let mut host_has_latin = false;
    let mut host_has_cyrillic_or_greek = false;

    for label in clean.split('.') {
        if label.is_empty() {
            continue;
        }
        if label.to_ascii_lowercase().starts_with("xn--") {
            return true;
        }
        for ch in label.chars() {
            if is_latin(ch) {
                host_has_latin = true;
            } else if is_cyrillic(ch) || is_greek(ch) {
                host_has_cyrillic_or_greek = true;
            }
            if host_has_latin && host_has_cyrillic_or_greek {
                return true;
            }
        }
    }

    if let Ok(url::Host::Domain(ascii_domain)) = url::Host::parse(clean)
        && ascii_domain
            .split('.')
            .any(|label| label.to_ascii_lowercase().starts_with("xn--"))
    {
        return true;
    }

    false
}

fn extract_visible_host(display_text: &str) -> Option<String> {
    let trimmed = display_text.trim();
    if trimmed.is_empty() || trimmed.contains(char::is_whitespace) {
        return None;
    }
    let lower = trimmed.to_ascii_lowercase();
    if lower.starts_with("http://") || lower.starts_with("https://") {
        let parsed = Url::parse(trimmed).ok()?;
        return parsed.host_str().map(|h| h.to_lowercase());
    }
    if let Some(caps) = BARE_DOMAIN_RE.captures(trimmed) {
        return Some(caps[1].to_lowercase());
    }
    None
}

pub(super) fn extract_html_links_and_mismatches(html: &str) -> (Vec<String>, Vec<MismatchedLink>) {
    let normalized_html = ammonia::Builder::default().clean(html).to_string();
    let mut link_hosts = BTreeSet::new();
    let mut mismatched = Vec::new();
    let mut seen_mismatches: HashSet<(String, String, String)> = HashSet::new();

    for caps in ANCHOR_RE.captures_iter(&normalized_html) {
        let attrs = caps.get(1).map(|m| m.as_str()).unwrap_or("");
        let Some(href_caps) = HREF_ATTR_RE.captures(attrs) else {
            continue;
        };
        let raw_href = href_caps.get(1).map(|m| m.as_str()).unwrap_or("").trim();
        let href = raw_href.replace("&amp;", "&").trim().to_owned();
        let Ok(parsed_href) = Url::parse(&href) else {
            continue;
        };
        let Some(target_host_raw) = parsed_href.host_str() else {
            continue;
        };
        let target_host = target_host_raw.to_lowercase();
        link_hosts.insert(target_host.clone());

        let inner_raw = caps.get(2).map(|m| m.as_str()).unwrap_or("");
        let with_block_breaks = BLOCK_BREAK_TAG_RE.replace_all(inner_raw, " ");
        let stripped_tags = HTML_TAG_RE.replace_all(&with_block_breaks, "");
        let decoded = stripped_tags.replace("&amp;", "&");
        let display_text = strip_zero_width(&decoded)
            .split_whitespace()
            .collect::<Vec<_>>()
            .join(" ");

        let has_userinfo = !parsed_href.username().is_empty() || parsed_href.password().is_some();
        let visible_host = extract_visible_host(&display_text);

        if has_userinfo {
            let display_host = visible_host.unwrap_or_else(|| {
                let user = parsed_href.username().trim();
                if !user.is_empty() {
                    user.to_lowercase()
                } else {
                    target_host.clone()
                }
            });
            let effective_display_text = if display_text.is_empty() {
                href.clone()
            } else {
                display_text
            };
            let dedup_key = (display_host.clone(), target_host.clone(), href.clone());
            if seen_mismatches.insert(dedup_key) {
                mismatched.push(MismatchedLink {
                    display_text: effective_display_text,
                    href,
                    display_host,
                    target_host,
                });
            }
            continue;
        }

        if let Some(display_host) = visible_host {
            let display_norm = display_host.strip_prefix("www.").unwrap_or(&display_host);
            let target_norm = target_host.strip_prefix("www.").unwrap_or(&target_host);
            let display_reg = registrable_domain(display_norm);
            let target_reg = registrable_domain(target_norm);
            if display_reg != target_reg {
                let dedup_key = (display_host.clone(), target_host.clone(), href.clone());
                if seen_mismatches.insert(dedup_key) {
                    mismatched.push(MismatchedLink {
                        display_text,
                        href,
                        display_host,
                        target_host,
                    });
                }
            }
        }
    }

    (link_hosts.into_iter().collect(), mismatched)
}
