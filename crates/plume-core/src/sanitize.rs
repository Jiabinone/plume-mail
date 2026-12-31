use regex::Regex;
use serde::{Deserialize, Serialize};
use std::collections::BTreeSet;
use std::sync::LazyLock;
use url::Url;

/// Result of sanitizing untrusted HTML email content.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct SanitizedHtml {
    /// Sanitized HTML safe for rendering in a webview.
    pub html: String,
    /// Total number of remote images and CSS `url()` assets blocked.
    pub blocked_remote_count: usize,
    /// Deduplicated list of all blocked remote hostnames.
    pub remote_hosts: Vec<String>,
    /// Number of blocked remote assets classified as tracking pixels or trackers.
    #[serde(default)]
    pub blocked_tracker_count: usize,
    /// Deduplicated list of hostnames classified as trackers.
    #[serde(default)]
    pub tracker_hosts: Vec<String>,
}

static IMG_TAG_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(r#"(?is)<img\b(?:[^>"']|"[^"]*"|'[^']*')*>"#).expect("valid img tag regex")
});

static IMG_SRC_ATTR_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(
        r#"(?i)\bsrc\s*=\s*(?:"\s*((?:https?:)?//[^"]+?)\s*"|'\s*((?:https?:)?//[^']+?)\s*')"#,
    )
    .expect("valid img src attr regex")
});

static ATTR_WIDTH_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(r#"(?i)\bwidth\s*=\s*["']?(\d+)(?:px)?["']?"#).expect("valid width attr regex")
});

static ATTR_HEIGHT_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(r#"(?i)\bheight\s*=\s*["']?(\d+)(?:px)?["']?"#).expect("valid height attr regex")
});

static STYLE_WIDTH_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(r"(?i)(?:^|[;\s])width\s*:\s*(\d+)(?:px)?\b").expect("valid style width regex")
});

static STYLE_HEIGHT_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(r"(?i)(?:^|[;\s])height\s*:\s*(\d+)(?:px)?\b").expect("valid style height regex")
});

static CSS_URL_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(r#"(?i)url\(\s*['"]?\s*((?:https?:)?//[^'")\s]+)\s*['"]?\s*\)"#)
        .expect("valid css url regex")
});

fn parse_remote_url(raw: &str) -> Option<Url> {
    let trimmed = raw.trim();
    if trimmed.starts_with("//") {
        Url::parse(&format!("https:{trimmed}")).ok()
    } else {
        Url::parse(trimmed).ok()
    }
}

const TRACKER_PATH_PATTERNS: &[&str] = &["/pixel", "/open", "/track", "/beacon", "/t/o"];
const TRACKER_HOST_PREFIXES: &[&str] = &["track.", "pixel.", "open.", "beacon."];
const TRACKER_HOST_DOMAINS: &[&str] = &[
    "doubleclick.net",
    "google-analytics.com",
    "sendgrid.net",
    "mailgun.org",
    "hubspot",
    "mailchimp",
    "list-manage.com",
    "klaviyo",
    "mixpanel",
];

fn has_tracking_pixel_dimensions(img_tag: &str) -> bool {
    let w = ATTR_WIDTH_RE
        .captures(img_tag)
        .or_else(|| STYLE_WIDTH_RE.captures(img_tag))
        .and_then(|c| c[1].parse::<u32>().ok());
    let h = ATTR_HEIGHT_RE
        .captures(img_tag)
        .or_else(|| STYLE_HEIGHT_RE.captures(img_tag))
        .and_then(|c| c[1].parse::<u32>().ok());
    match (w, h) {
        (Some(w), Some(h)) => w <= 1 && h <= 1,
        (Some(w), None) => w <= 1,
        (None, Some(h)) => h <= 1,
        (None, None) => false,
    }
}

fn is_tracker_url(parsed: &Url) -> bool {
    let path_lower = parsed.path().to_ascii_lowercase();
    if TRACKER_PATH_PATTERNS
        .iter()
        .any(|pat| path_lower.contains(pat))
    {
        return true;
    }
    if let Some(host) = parsed.host_str() {
        let host_lower = host.to_ascii_lowercase();
        if TRACKER_HOST_PREFIXES
            .iter()
            .any(|prefix| host_lower.starts_with(prefix))
        {
            return true;
        }
        if TRACKER_HOST_DOMAINS
            .iter()
            .any(|dom| host_lower.contains(dom))
        {
            return true;
        }
    }
    false
}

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
        .add_url_schemes(["cid", "mailto", "data"])
        .url_relative(ammonia::UrlRelative::Deny)
        .attribute_filter(|element, attribute, value| {
            let trimmed = value.trim();
            let lower = trimmed.to_ascii_lowercase();
            if element == "a" && attribute == "href" {
                if lower.starts_with("http://")
                    || lower.starts_with("https://")
                    || lower.starts_with("mailto:")
                {
                    return Some(value.into());
                }
                return None;
            }
            if !(element == "img" && attribute == "src")
                && (lower.starts_with("data:") || lower.starts_with("cid:"))
            {
                return None;
            }
            Some(value.into())
        });

    let cleaned = builder.clean(raw_html).to_string();
    if allow_remote {
        return SanitizedHtml {
            html: cleaned,
            blocked_remote_count: 0,
            remote_hosts: Vec::new(),
            blocked_tracker_count: 0,
            tracker_hosts: Vec::new(),
        };
    }

    let mut blocked_count = 0usize;
    let mut hosts = BTreeSet::new();
    let mut blocked_tracker_count = 0usize;
    let mut tracker_hosts = BTreeSet::new();

    let after_img = IMG_TAG_RE.replace_all(&cleaned, |tag_caps: &regex::Captures<'_>| {
        let full_tag = &tag_caps[0];
        let Some(src_caps) = IMG_SRC_ATTR_RE.captures(full_tag) else {
            return full_tag.to_owned();
        };
        let remote_url = src_caps
            .get(1)
            .or_else(|| src_caps.get(2))
            .map(|m| m.as_str().trim())
            .unwrap_or("");
        blocked_count += 1;

        let parsed = parse_remote_url(remote_url);
        let host = parsed
            .as_ref()
            .and_then(|u| u.host_str())
            .map(str::to_lowercase);
        if let Some(ref h) = host {
            hosts.insert(h.clone());
        }

        let is_tracker =
            has_tracking_pixel_dimensions(full_tag) || parsed.as_ref().is_some_and(is_tracker_url);
        if is_tracker {
            blocked_tracker_count += 1;
            if let Some(h) = host {
                tracker_hosts.insert(h);
            }
        }

        IMG_SRC_ATTR_RE
            .replace(
                full_tag,
                format!(r#"data-plume-blocked-src="{remote_url}" alt="[Remote image blocked]""#),
            )
            .into_owned()
    });

    let after_css = CSS_URL_RE.replace_all(&after_img, |caps: &regex::Captures<'_>| {
        let remote_url = caps[1].trim();
        blocked_count += 1;
        if let Some(parsed) = parse_remote_url(remote_url) {
            if let Some(host) = parsed.host_str() {
                let host_lower = host.to_lowercase();
                hosts.insert(host_lower.clone());
                if is_tracker_url(&parsed) {
                    blocked_tracker_count += 1;
                    tracker_hosts.insert(host_lower);
                }
            } else if is_tracker_url(&parsed) {
                blocked_tracker_count += 1;
            }
        }
        "none".to_owned()
    });

    SanitizedHtml {
        html: after_css.into_owned(),
        blocked_remote_count: blocked_count,
        remote_hosts: hosts.into_iter().collect(),
        blocked_tracker_count,
        tracker_hosts: tracker_hosts.into_iter().collect(),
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
        assert_eq!(out.blocked_tracker_count, 1);
        assert_eq!(out.tracker_hosts, vec!["track.example.com".to_owned()]);
        assert!(out.html.contains("data-plume-blocked-src"));
        assert!(out.html.contains("cid:inline-logo"));
    }

    #[test]
    fn classifies_trackers_separately_from_normal_remote_images() {
        let raw = r#"
            <div>
                <img src="https://cdn.example.com/hero.png" width="600" height="300" />
                <img src="https://cdn.example.com/spacer.gif" width="1" height="1" />
                <img style="width:1px; height:1px" src="https://images.company.com/clear.png" />
                <img src="https://mail.partner.io/t/o/abc123" />
                <img src="https://u123.ct.sendgrid.net/wf/open?upn=xyz" />
                <div style="background-image: url('https://pixel.analytics.example/beacon.png')"></div>
            </div>
        "#;
        let out = sanitize_email_html(raw, false);
        assert_eq!(out.blocked_remote_count, 6);
        assert_eq!(out.blocked_tracker_count, 5);
        assert!(out.tracker_hosts.contains(&"cdn.example.com".to_owned()));
        assert!(out.tracker_hosts.contains(&"images.company.com".to_owned()));
        assert!(out.tracker_hosts.contains(&"mail.partner.io".to_owned()));
        assert!(
            out.tracker_hosts
                .contains(&"u123.ct.sendgrid.net".to_owned())
        );
        assert!(
            out.tracker_hosts
                .contains(&"pixel.analytics.example".to_owned())
        );
    }

    #[test]
    fn allows_remote_images_when_explicitly_permitted() {
        let raw = r#"<img src="https://track.example.com/pixel.gif" width="1" height="1" />"#;
        let out = sanitize_email_html(raw, true);
        assert_eq!(out.blocked_remote_count, 0);
        assert_eq!(out.blocked_tracker_count, 0);
        assert!(out.tracker_hosts.is_empty());
        assert!(out.html.contains("https://track.example.com/pixel.gif"));
    }

    #[test]
    fn strips_data_cid_and_relative_hrefs_while_preserving_inline_img_src() {
        let raw = r#"
            <a href="data:text/html,<h1>Phish</h1>">Click Data</a>
            <a href="cid:evil-part">Click Cid</a>
            <a href="/relative/path">Click Relative</a>
            <a href="https://example.com/ok">Safe Link</a>
            <a href="mailto:support@example.com">Safe Mailto</a>
            <img src="cid:inline-logo" />
            <img src="data:image/png;base64,iVBORw0KGgo=" />
        "#;
        let out = sanitize_email_html(raw, false);
        assert!(
            !out.html.contains("data:text/html"),
            "data: href must be stripped: {}",
            out.html
        );
        assert!(
            !out.html.contains("cid:evil-part"),
            "cid: href must be stripped: {}",
            out.html
        );
        assert!(
            !out.html.contains("/relative/path"),
            "relative href must be denied: {}",
            out.html
        );
        assert!(out.html.contains(r#"href="https://example.com/ok""#));
        assert!(out.html.contains(r#"href="mailto:support@example.com""#));
        assert!(out.html.contains(r#"src="cid:inline-logo""#));
        assert!(
            out.html
                .contains(r#"src="data:image/png;base64,iVBORw0KGgo=""#)
        );
    }

    #[test]
    fn blocks_leading_space_gt_attr_and_protocol_relative_tracker_bypasses() {
        let raw = r#"
            <img src=" https://track.evil.com/pixel.gif" width="1" height="1">
            <img alt="1 > 0" src="https://pixel.evil.com/open.gif">
            <div style="background-image: url('//beacon.evil.com/t/o/abc')"></div>
        "#;
        let out = sanitize_email_html(raw, false);
        assert_eq!(
            out.blocked_remote_count, 3,
            "all 3 remote trackers must be blocked, html: {}",
            out.html
        );
        assert_eq!(
            out.blocked_tracker_count, 3,
            "all 3 must be classified as trackers, html: {}",
            out.html
        );
        assert!(out.tracker_hosts.contains(&"track.evil.com".to_owned()));
        assert!(out.tracker_hosts.contains(&"pixel.evil.com".to_owned()));
        assert!(out.tracker_hosts.contains(&"beacon.evil.com".to_owned()));
        assert!(!out.html.contains(r#" src=" https://track.evil.com"#));
        assert!(!out.html.contains(r#" src="https://pixel.evil.com"#));
        assert!(
            out.html
                .contains(r#"data-plume-blocked-src="https://track.evil.com/pixel.gif""#)
        );
        assert!(
            out.html
                .contains(r#"data-plume-blocked-src="https://pixel.evil.com/open.gif""#)
        );
        assert!(!out.html.contains("//beacon.evil.com"));
    }
}
