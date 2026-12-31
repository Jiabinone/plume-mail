#![forbid(unsafe_code)]

use std::fmt::Write as _;

fn decode_html_entities(input: &str) -> String {
    let mut out = String::with_capacity(input.len());
    let mut rest = input;
    while let Some(amp_idx) = rest.find('&') {
        out.push_str(&rest[..amp_idx]);
        let after = &rest[amp_idx + 1..];
        if let Some(semi) = after.find(';').filter(|&i| i <= 12)
            && let Some(decoded) = decode_single_entity(&after[..semi])
        {
            out.push_str(&decoded);
            rest = &after[semi + 1..];
            continue;
        }
        out.push('&');
        rest = after;
    }
    out.push_str(rest);
    out
}

fn decode_single_entity(entity: &str) -> Option<String> {
    let named = match entity {
        "amp" => "&",
        "lt" => "<",
        "gt" => ">",
        "quot" => "\"",
        "apos" | "#39" => "'",
        "nbsp" => " ",
        "mdash" => "—",
        "ndash" => "–",
        "hellip" => "…",
        "copy" => "©",
        _ => "",
    };
    if !named.is_empty() {
        return Some(named.to_owned());
    }
    let code = if let Some(hex) = entity
        .strip_prefix("#x")
        .or_else(|| entity.strip_prefix("#X"))
    {
        u32::from_str_radix(hex, 16).ok()?
    } else {
        entity.strip_prefix('#')?.parse::<u32>().ok()?
    };
    char::from_u32(code).map(|c| c.to_string())
}

fn strip_ignored_html_blocks(html: &str) -> String {
    let mut cleaned = strip_html_pair(html, "<!--", "-->");
    for tag in ["style", "script", "head"] {
        cleaned = strip_html_tag_section(&cleaned, &format!("<{tag}"), &format!("</{tag}>"));
    }
    cleaned
}

fn strip_html_pair(input: &str, open: &str, close: &str) -> String {
    let mut out = String::with_capacity(input.len());
    let mut rest = input;
    while let Some(start) = rest.find(open) {
        out.push_str(&rest[..start]);
        match rest[start + open.len()..].find(close) {
            Some(end) => rest = &rest[start + open.len() + end + close.len()..],
            None => return out,
        }
    }
    out.push_str(rest);
    out
}

fn strip_html_tag_section(input: &str, open_prefix: &str, close_tag: &str) -> String {
    let lower = input.to_ascii_lowercase();
    let mut out = String::with_capacity(input.len());
    let mut cursor = 0usize;
    while cursor < input.len() {
        let Some(rel_start) = lower[cursor..].find(open_prefix) else {
            out.push_str(&input[cursor..]);
            break;
        };
        let start = cursor + rel_start;
        let after_prefix = start + open_prefix.len();
        if !input[after_prefix..]
            .chars()
            .next()
            .is_some_and(|c| c == '>' || c.is_whitespace())
        {
            out.push_str(&input[cursor..after_prefix]);
            cursor = after_prefix;
            continue;
        }
        out.push_str(&input[cursor..start]);
        match lower[after_prefix..].find(close_tag) {
            Some(rel_end) => cursor = after_prefix + rel_end + close_tag.len(),
            None => break,
        }
    }
    out
}

#[derive(Debug, Clone, Copy)]
enum HtmlListKind {
    Unordered,
    Ordered(usize),
}

#[derive(Default)]
struct HtmlMdWriter {
    out: String,
    in_pre: bool,
    in_code: bool,
    blockquote_depth: usize,
    list_stack: Vec<HtmlListKind>,
    link_href: Option<String>,
    link_text: String,
}

impl HtmlMdWriter {
    fn target_mut(&mut self) -> &mut String {
        if self.link_href.is_some() {
            &mut self.link_text
        } else {
            &mut self.out
        }
    }

    fn ensure_newlines(&mut self, count: usize) {
        if self.link_href.is_some() || self.out.is_empty() {
            return;
        }
        let existing = self.out.chars().rev().take_while(|&c| c == '\n').count();
        for _ in existing..count {
            self.out.push('\n');
        }
    }

    fn push_blockquote_prefix(&mut self) {
        if self.link_href.is_none()
            && !self.in_pre
            && (self.out.is_empty() || self.out.ends_with('\n'))
            && self.blockquote_depth > 0
        {
            self.out.push_str(&"> ".repeat(self.blockquote_depth));
        }
    }

    fn push_text(&mut self, raw: &str) {
        let decoded = decode_html_entities(raw);
        if self.in_pre {
            self.target_mut().push_str(&decoded.replace("\r\n", "\n"));
            return;
        }
        let had_leading_ws = decoded.chars().next().is_some_and(char::is_whitespace);
        let had_trailing_ws = decoded.chars().next_back().is_some_and(char::is_whitespace);
        let core = decoded.split_whitespace().collect::<Vec<_>>().join(" ");
        let at_boundary = if self.link_href.is_some() {
            self.link_text.is_empty() || self.link_text.ends_with(' ')
        } else {
            self.out.is_empty() || self.out.ends_with(['\n', ' ']) || self.out.ends_with("> ")
        };
        if core.is_empty() {
            if !decoded.is_empty() && !at_boundary {
                self.target_mut().push(' ');
            }
            return;
        }
        self.push_blockquote_prefix();
        if had_leading_ws && !at_boundary {
            self.target_mut().push(' ');
        }
        self.target_mut().push_str(&core);
        if had_trailing_ws {
            self.target_mut().push(' ');
        }
    }

    fn flush_link(&mut self) {
        let Some(href) = self.link_href.take() else {
            return;
        };
        let label = self.link_text.trim().to_owned();
        self.link_text.clear();
        let href = href.trim();
        if href.is_empty() {
            if !label.is_empty() {
                self.push_blockquote_prefix();
                self.out.push_str(&label);
            }
            return;
        }
        self.push_blockquote_prefix();
        if label.is_empty() || label == href {
            let _ = write!(self.out, "[{href}]({href})");
        } else {
            let _ = write!(self.out, "[{label}]({href})");
        }
    }

    fn handle_tag(&mut self, raw_tag: &str) {
        let trimmed = raw_tag.trim();
        if trimmed.is_empty() || trimmed.starts_with(['!', '?']) {
            return;
        }
        let closing = trimmed.starts_with('/');
        let body = trimmed.trim_start_matches('/').trim_end_matches('/').trim();
        let name = body
            .split_whitespace()
            .next()
            .unwrap_or("")
            .to_ascii_lowercase();

        if matches!(name.as_str(), "code" | "strong" | "b" | "em" | "i") {
            if !self.in_pre {
                match (closing, name.as_str()) {
                    (false, "code") => {
                        self.in_code = true;
                        self.target_mut().push('`');
                    }
                    (true, "code") if self.in_code => {
                        self.target_mut().push('`');
                        self.in_code = false;
                    }
                    (_, "strong" | "b") => self.target_mut().push_str("**"),
                    (_, "em" | "i") => self.target_mut().push('*'),
                    _ => {}
                }
            }
            return;
        }

        if name == "a" {
            self.flush_link();
            if !closing && let Some(href) = extract_attr(body, "href") {
                self.link_href = Some(href);
                self.link_text.clear();
            }
            return;
        }

        if self.in_pre {
            if !closing && name == "br" {
                self.target_mut().push('\n');
            } else if closing && name == "pre" {
                if !self.out.ends_with('\n') {
                    self.out.push('\n');
                }
                self.out.push_str("```");
                self.in_pre = false;
                self.ensure_newlines(2);
            }
            return;
        }

        self.flush_link();
        match (closing, name.as_str()) {
            (false, "br") => self.ensure_newlines(1),
            (false, "hr") => {
                self.ensure_newlines(2);
                self.out.push_str("---");
                self.ensure_newlines(2);
            }
            (false, "h1" | "h2" | "h3" | "h4" | "h5" | "h6") => {
                self.ensure_newlines(2);
                self.push_blockquote_prefix();
                let level = name[1..].parse::<usize>().unwrap_or(1).clamp(1, 6);
                self.out.push_str(&"#".repeat(level));
                self.out.push(' ');
            }
            (true, "h1" | "h2" | "h3" | "h4" | "h5" | "h6") | (_, "p") => self.ensure_newlines(2),
            (_, "div" | "section" | "article" | "tr") | (true, "li") => self.ensure_newlines(1),
            (false, "blockquote") => {
                self.ensure_newlines(2);
                self.blockquote_depth += 1;
            }
            (true, "blockquote") => {
                self.blockquote_depth = self.blockquote_depth.saturating_sub(1);
                self.ensure_newlines(2);
            }
            (false, "ul" | "ol") => {
                self.ensure_newlines(1);
                self.list_stack.push(if name == "ol" {
                    HtmlListKind::Ordered(1)
                } else {
                    HtmlListKind::Unordered
                });
            }
            (true, "ul" | "ol") => {
                self.list_stack.pop();
                self.ensure_newlines(if self.list_stack.is_empty() { 2 } else { 1 });
            }
            (false, "li") => {
                self.ensure_newlines(1);
                self.push_blockquote_prefix();
                self.out
                    .push_str(&" ".repeat(self.list_stack.len().saturating_sub(1) * 2));
                match self.list_stack.last_mut() {
                    Some(HtmlListKind::Ordered(n)) => {
                        let _ = write!(self.out, "{n}. ");
                        *n += 1;
                    }
                    _ => self.out.push_str("- "),
                }
            }
            (false, "pre") => {
                self.ensure_newlines(2);
                self.in_pre = true;
                self.out.push_str("```\n");
            }
            (false, "td" | "th") if !self.out.is_empty() && !self.out.ends_with(['\n', ' ']) => {
                self.out.push(' ')
            }
            _ => {}
        }
    }

    fn finish(mut self) -> String {
        self.flush_link();
        normalize_markdown_whitespace(&self.out)
    }
}

fn extract_attr(tag_body: &str, attr_name: &str) -> Option<String> {
    let lower = tag_body.to_ascii_lowercase();
    let mut from = 0usize;
    while let Some(rel) = lower[from..].find(attr_name) {
        let idx = from + rel;
        let before_ok = idx == 0
            || tag_body[..idx]
                .chars()
                .next_back()
                .is_some_and(char::is_whitespace);
        if before_ok
            && let Some(after_eq) = tag_body[idx + attr_name.len()..]
                .trim_start()
                .strip_prefix('=')
        {
            let val = after_eq.trim_start();
            for quote in ['"', '\''] {
                if let Some(rest) = val.strip_prefix(quote) {
                    let end = rest.find(quote).unwrap_or(rest.len());
                    return Some(decode_html_entities(&rest[..end]));
                }
            }
            let end = val
                .find(|c: char| c.is_whitespace() || c == '>')
                .unwrap_or(val.len());
            return Some(decode_html_entities(&val[..end]));
        }
        from = idx + attr_name.len();
    }
    None
}

/// Converts HTML into clean deterministic Markdown when `text_body` is absent.
pub(crate) fn html_to_markdown(html: &str) -> String {
    let cleaned = strip_ignored_html_blocks(html);
    let mut writer = HtmlMdWriter::default();
    let mut rest = cleaned.as_str();
    while let Some(lt) = rest.find('<') {
        if lt > 0 {
            writer.push_text(&rest[..lt]);
        }
        let after = &rest[lt + 1..];
        match after.find('>') {
            Some(gt) => {
                writer.handle_tag(&after[..gt]);
                rest = &after[gt + 1..];
            }
            None => {
                writer.push_text(&rest[lt..]);
                rest = "";
                break;
            }
        }
    }
    if !rest.is_empty() {
        writer.push_text(rest);
    }
    writer.finish()
}

pub(super) fn normalize_markdown_whitespace(raw: &str) -> String {
    let normalized = raw.replace("\r\n", "\n");
    let mut out = String::with_capacity(normalized.len());
    let mut blank_run = 0usize;
    for line in normalized.lines() {
        let trimmed = line.trim_end();
        if trimmed.is_empty() {
            blank_run += 1;
            if blank_run <= 1 && !out.is_empty() {
                out.push('\n');
            }
        } else {
            blank_run = 0;
            out.push_str(trimmed);
            out.push('\n');
        }
    }
    out.trim().to_owned()
}

/// Strips trailing quoted reply attribution chains and `>` quote tails while keeping inline content.
pub(crate) fn strip_quoted_replies(body: &str) -> String {
    let normalized = body.replace("\r\n", "\n");
    let mut lines: Vec<&str> = normalized.lines().collect();
    if let Some(cut_idx) = find_quote_chain_start(&lines) {
        lines.truncate(cut_idx);
    }
    while let Some(last) = lines.last() {
        let trimmed = last.trim();
        if trimmed.is_empty() || trimmed.starts_with('>') {
            lines.pop();
        } else {
            break;
        }
    }
    normalize_markdown_whitespace(&lines.join("\n"))
}

fn find_quote_chain_start(lines: &[&str]) -> Option<usize> {
    for (i, line) in lines.iter().enumerate() {
        let trimmed = line.trim();
        let lower = trimmed.to_ascii_lowercase();
        if lower.starts_with("-----original message-----") || lower == "--- original message ---" {
            return Some(i);
        }
        let next_window = &lines[(i + 1).min(lines.len())..(i + 4).min(lines.len())];
        let has_hdr = |p: &str| {
            next_window
                .iter()
                .any(|l| l.trim_start().to_ascii_lowercase().starts_with(p))
        };
        if trimmed.len() >= 10 && trimmed.chars().all(|c| c == '_') && has_hdr("from:") {
            return Some(i);
        }
        if lower.starts_with("from:") && (has_hdr("sent:") || has_hdr("date:")) {
            return Some(i);
        }
        if lower.starts_with("on ") && lower.ends_with("wrote:") && trimmed.len() <= 240 {
            return Some(i);
        }
        if lower.starts_with("on ")
            && trimmed.len() <= 200
            && let Some(nt) = lines.get(i + 1).map(|s| s.trim())
            && !nt.starts_with('>')
            && nt.to_ascii_lowercase().ends_with("wrote:")
            && nt.len() <= 160
        {
            return Some(i);
        }
    }
    None
}
