use regex::Regex;
use serde::{Deserialize, Serialize};
use std::collections::BTreeSet;
use std::sync::LazyLock;
use url::Url;

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct SanitizedHtml {
    pub html: String,
    pub blocked_remote_count: usize,
    pub remote_hosts: Vec<String>,
}

static IMG_SRC_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(r#"(?i)(<img\b[^>]*?)\bsrc\s*=\s*(?:"(https?://[^"]+)"|'(https?://[^']+)')"#)
        .expect("valid img src regex")
});

static CSS_URL_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(r#"(?i)url\(\s*['"]?(https?://[^'")\s]+)['"]?\s*\)"#).expect("valid css url regex")
});

/// Sanitizes untrusted email HTML using `ammonia` and optionally blocks remote images & tracking pixels.
pub fn sanitize_email_html(raw_html: &str, allow_remote: bool) -> SanitizedHtml {
    let mut builder = ammonia::Builder::default();
    builder
        .add_generic_attributes([
            "style",
            "class",
            "align",
            "width",
            "height",
            "bgcolor",
            "cellpadding",
            "cellspacing",
            "border",
        ])
        .add_url_schemes(["cid", "mailto", "data"]);

    let cleaned = builder.clean(raw_html).to_string();
    if allow_remote {
        return SanitizedHtml {
            html: cleaned,
            blocked_remote_count: 0,
            remote_hosts: Vec::new(),
        };
    }

    let mut blocked_count = 0usize;
    let mut hosts = BTreeSet::new();

    let after_img = IMG_SRC_RE.replace_all(&cleaned, |caps: &regex::Captures<'_>| {
        let prefix = &caps[1];
        let remote_url = caps
            .get(2)
            .or_else(|| caps.get(3))
            .map(|m| m.as_str())
            .unwrap_or("");
        blocked_count += 1;
        if let Ok(parsed) = Url::parse(remote_url)
            && let Some(host) = parsed.host_str()
        {
            hosts.insert(host.to_owned());
        }
        format!(r#"{prefix}data-plume-blocked-src="{remote_url}" alt="[Remote image blocked]""#)
    });

    let after_css = CSS_URL_RE.replace_all(&after_img, |caps: &regex::Captures<'_>| {
        let remote_url = &caps[1];
        blocked_count += 1;
        if let Ok(parsed) = Url::parse(remote_url)
            && let Some(host) = parsed.host_str()
        {
            hosts.insert(host.to_owned());
        }
        "none".to_owned()
    });

    SanitizedHtml {
        html: after_css.into_owned(),
        blocked_remote_count: blocked_count,
        remote_hosts: hosts.into_iter().collect(),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn strips_scripts_and_blocks_remote_trackers_by_default() {
        let raw = r#"
            <div>
                <script>alert('xss')</script>
                <p onclick="evil()">Hello</p>
                <img src="https://track.example.com/pixel.gif" width="1" height="1" />
                <img src="cid:inline-logo" />
            </div>
        "#;
        let out = sanitize_email_html(raw, false);
        assert!(!out.html.contains("<script"));
        assert!(!out.html.contains("onclick"));
        assert_eq!(out.blocked_remote_count, 1);
        assert_eq!(out.remote_hosts, vec!["track.example.com".to_owned()]);
        assert!(out.html.contains("data-plume-blocked-src"));
        assert!(out.html.contains("cid:inline-logo"));
    }

    #[test]
    fn allows_remote_images_when_explicitly_permitted() {
        let raw = r#"<img src="https://cdn.example.com/hero.png" />"#;
        let out = sanitize_email_html(raw, true);
        assert_eq!(out.blocked_remote_count, 0);
        assert!(out.html.contains("https://cdn.example.com/hero.png"));
    }
}
