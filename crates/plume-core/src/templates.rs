//! Pure reply-template variable rendering and shortcut normalization.

/// Deterministic substitution context for [`render_template_body`].
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct TemplateRenderContext {
    /// Recipient display name; falls back to the email local part when empty.
    pub sender_name: Option<String>,
    /// Recipient email address.
    pub sender_email: Option<String>,
    /// Current compose subject (leading `Re:` / `Fwd:` prefixes are stripped automatically).
    pub subject: Option<String>,
    /// Localized date string (typically `YYYY-MM-DD`).
    pub date: Option<String>,
    /// Active sending account display name.
    pub my_name: Option<String>,
}

/// Normalizes a quick-reply template shortcut token by trimming whitespace,
/// stripping any leading `/` characters, lowercasing, and keeping only
/// alphanumeric characters, `_`, and `-` (matching Swift `ReplyTemplateRenderer`).
pub fn normalize_template_shortcut(raw: &str) -> String {
    raw.trim()
        .trim_start_matches('/')
        .trim()
        .to_lowercase()
        .chars()
        .filter(|ch| ch.is_alphanumeric() || *ch == '_' || *ch == '-')
        .collect()
}

/// Strips repeated leading reply/forward prefixes (`Re:`, `Fwd:`, `Fw:`, `回复:`, `转发:`)
/// from a subject string so `{{subject}}` renders cleanly inside reply templates.
fn strip_subject_prefixes(raw: &str) -> String {
    let mut current = raw.trim();
    loop {
        let next = strip_one_prefix(current);
        if next.len() == current.len() {
            break;
        }
        current = next.trim_start();
    }
    current.to_owned()
}

fn strip_one_prefix(s: &str) -> &str {
    // ASCII case-insensitive prefixes
    for prefix in ["re:", "fwd:", "fw:"] {
        if s.len() >= prefix.len()
            && s.is_char_boundary(prefix.len())
            && s[..prefix.len()].eq_ignore_ascii_case(prefix)
        {
            return &s[prefix.len()..];
        }
    }
    // Common CJK localized prefixes (full-width or ASCII colon)
    for prefix in ["回复:", "回复：", "转发:", "转发：", "答复:", "答复："] {
        if let Some(rest) = s.strip_prefix(prefix) {
            return rest;
        }
    }
    s
}

/// Resolves the effective recipient display name: uses `sender_name` when non-empty,
/// otherwise falls back to the local part of `sender_email` (before `@`).
fn resolve_sender_name(ctx: &TemplateRenderContext) -> String {
    if let Some(name) = ctx.sender_name.as_deref().map(str::trim)
        && !name.is_empty()
    {
        return name.to_owned();
    }
    if let Some(email) = ctx.sender_email.as_deref().map(str::trim)
        && !email.is_empty()
    {
        return email.split('@').next().unwrap_or(email).trim().to_owned();
    }
    String::new()
}

/// Renders a reply template body by substituting supported deterministic placeholders:
/// - `{{sender_name}}`
/// - `{{sender_email}}`
/// - `{{subject}}`
/// - `{{date}}`
/// - `{{my_name}}`
pub fn render_template_body(body: &str, ctx: &TemplateRenderContext) -> String {
    let sender_name = resolve_sender_name(ctx);
    let sender_email = ctx
        .sender_email
        .as_deref()
        .map(str::trim)
        .unwrap_or_default();
    let subject = ctx
        .subject
        .as_deref()
        .map(strip_subject_prefixes)
        .unwrap_or_default();
    let date = ctx.date.as_deref().map(str::trim).unwrap_or_default();
    let my_name = ctx.my_name.as_deref().map(str::trim).unwrap_or_default();

    body.replace("{{sender_name}}", &sender_name)
        .replace("{{sender_email}}", sender_email)
        .replace("{{subject}}", &subject)
        .replace("{{date}}", date)
        .replace("{{my_name}}", my_name)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn normalize_shortcut_strips_leading_slashes_and_lowercases() {
        assert_eq!(normalize_template_shortcut("/ack"), "ack");
        assert_eq!(normalize_template_shortcut("  ///MEET  "), "meet");
        assert_eq!(normalize_template_shortcut("Thx"), "thx");
        assert_eq!(normalize_template_shortcut("   /   "), "");
        assert_eq!(normalize_template_shortcut(""), "");
    }

    #[test]
    fn render_template_substitutes_all_five_placeholders() {
        let ctx = TemplateRenderContext {
            sender_name: Some("林知遥".to_owned()),
            sender_email: Some("zhiyao.lin@studio.example.com".to_owned()),
            subject: Some("Re: Fwd: Plume macOS 视觉评审".to_owned()),
            date: Some("2026-12-30".to_owned()),
            my_name: Some("Jiabin Feng".to_owned()),
        };
        let tpl = "Hi {{sender_name}} ({{sender_email}}),\nRegarding {{subject}} on {{date}}.\nBest,\n{{my_name}}";
        let rendered = render_template_body(tpl, &ctx);
        assert_eq!(
            rendered,
            "Hi 林知遥 (zhiyao.lin@studio.example.com),\nRegarding Plume macOS 视觉评审 on 2026-12-30.\nBest,\nJiabin Feng"
        );
    }

    #[test]
    fn render_template_falls_back_to_email_local_part_when_sender_name_missing() {
        let ctx = TemplateRenderContext {
            sender_name: Some("   ".to_owned()),
            sender_email: Some("alex.chen@gmail.com".to_owned()),
            subject: Some("回复：周末徒步确认".to_owned()),
            date: None,
            my_name: None,
        };
        let rendered =
            render_template_body("Hello {{sender_name}}, re: {{subject}} [{{date}}]", &ctx);
        assert_eq!(rendered, "Hello alex.chen, re: 周末徒步确认 []");
    }

    #[test]
    fn render_template_preserves_unknown_placeholders_and_handles_empty_context() {
        let ctx = TemplateRenderContext::default();
        let rendered = render_template_body("Hi {{sender_name}}, {{unknown_var}}", &ctx);
        assert_eq!(rendered, "Hi , {{unknown_var}}");
    }
}
