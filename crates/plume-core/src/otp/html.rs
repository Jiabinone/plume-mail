use regex::Regex;
use std::sync::LazyLock;

use super::scoring::{is_basic_plausible_code, normalize_code};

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

static PROMINENT_CODE_TEXT_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(r"^(?:G-)?([0-9]{4,8}|[0-9]{3}[- ][0-9]{3}|[0-9]{4}[- ][0-9]{4}|[A-Z0-9]{6,8})$")
        .expect("valid prominent code text regex")
});

#[derive(Debug, Clone)]
pub(super) struct HtmlProminentCode {
    pub(super) normalized_code: String,
    pub(super) visual_bonus: f32,
    pub(super) is_split_cell: bool,
}

#[derive(Debug, Clone)]
pub(super) struct HtmlSignals {
    pub(super) plain_text: String,
    pub(super) prominent_codes: Vec<HtmlProminentCode>,
}

pub(super) fn normalize_text(input: &str) -> String {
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

pub(super) fn decode_html_entities(input: &str) -> String {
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

pub(super) fn extract_html_signals(html: &str) -> HtmlSignals {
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
