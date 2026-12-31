use serde::{Deserialize, Serialize};
use std::net::{IpAddr, Ipv4Addr};
use url::{Host, Url};

#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct UnsubscribeInfo {
    pub https_url: Option<String>,
    pub mailto: Option<String>,
    pub one_click: bool,
}

fn is_disallowed_v4(ip: Ipv4Addr) -> bool {
    let octets = ip.octets();
    let is_this_network = octets[0] == 0;
    let is_cgnat = octets[0] == 100 && (octets[1] & 0b1100_0000) == 64;
    let is_benchmark = octets[0] == 198 && (octets[1] & 0xfe) == 18;
    let is_reserved = octets[0] >= 240;

    ip.is_loopback()
        || ip.is_private()
        || ip.is_link_local()
        || ip.is_unspecified()
        || ip.is_broadcast()
        || ip.is_multicast()
        || ip.is_documentation()
        || is_this_network
        || is_cgnat
        || is_benchmark
        || is_reserved
}

/// Returns `true` if `ip` is loopback, private, link-local, unspecified, multicast,
/// documentation, broadcast, CGNAT (`100.64.0.0/10`), benchmark/reserved, NAT64
/// local-use (`64:ff9b:1::/48`), discard (`0100::/64`), or an IPv4-mapped,
/// IPv4-compatible, IPv4-translated, or NAT64 well-known IPv6 address pointing to
/// any disallowed IPv4 range.
pub fn is_disallowed_ip(ip: IpAddr) -> bool {
    match ip {
        IpAddr::V4(v4) => is_disallowed_v4(v4),
        IpAddr::V6(v6) => {
            // Covers both IPv4-mapped (::ffff:0:0/96) and deprecated IPv4-compatible (::/96)
            if let Some(v4) = v6.to_ipv4()
                && is_disallowed_v4(v4)
            {
                return true;
            }
            let seg = v6.segments();
            // IPv4-translated ::ffff:0:0:0/96
            if seg[0..4] == [0, 0, 0, 0] && seg[4] == 0xffff && seg[5] == 0 {
                let v4 = Ipv4Addr::new(
                    (seg[6] >> 8) as u8,
                    seg[6] as u8,
                    (seg[7] >> 8) as u8,
                    seg[7] as u8,
                );
                if is_disallowed_v4(v4) {
                    return true;
                }
            }
            // NAT64 well-known prefix 64:ff9b::/96
            if seg[0] == 0x0064 && seg[1] == 0xff9b && seg[2..6] == [0, 0, 0, 0] {
                let v4 = Ipv4Addr::new(
                    (seg[6] >> 8) as u8,
                    seg[6] as u8,
                    (seg[7] >> 8) as u8,
                    seg[7] as u8,
                );
                if is_disallowed_v4(v4) {
                    return true;
                }
            }

            let is_unique_local = (seg[0] & 0xfe00) == 0xfc00;
            let is_link_local = (seg[0] & 0xffc0) == 0xfe80;
            let is_site_local = (seg[0] & 0xffc0) == 0xfec0;
            let is_documentation = seg[0] == 0x2001 && seg[1] == 0x0db8;
            let is_nat64_local = seg[0] == 0x0064 && seg[1] == 0xff9b && seg[2] == 0x0001;
            let is_discard = seg[0] == 0x0100 && seg[1..4] == [0, 0, 0];

            v6.is_loopback()
                || v6.is_unspecified()
                || v6.is_multicast()
                || is_unique_local
                || is_link_local
                || is_site_local
                || is_documentation
                || is_nat64_local
                || is_discard
        }
    }
}

/// Validates that `raw` is a public `https://` URL safe for SSRF-guarded navigation or POST.
pub fn validate_public_https_url(raw: &str) -> Result<String, String> {
    let trimmed = raw.trim();
    if trimmed.is_empty() {
        return Err("empty unsubscribe URL".to_owned());
    }
    let parsed = Url::parse(trimmed).map_err(|e| format!("invalid URL: {e}"))?;
    if !parsed.scheme().eq_ignore_ascii_case("https") {
        return Err("unsubscribe URL must use https scheme".to_owned());
    }
    if !parsed.username().is_empty() || parsed.password().is_some() {
        return Err("unsubscribe URL must not contain embedded credentials".to_owned());
    }

    match parsed.host() {
        Some(Host::Domain(domain)) => {
            let norm = domain.trim_end_matches('.').to_ascii_lowercase();
            if norm.is_empty()
                || norm == "localhost"
                || norm.ends_with(".localhost")
                || norm.ends_with(".local")
                || norm.ends_with(".internal")
            {
                return Err(format!("disallowed unsubscribe host '{domain}'"));
            }
            if let Ok(ip) = norm.parse::<IpAddr>()
                && is_disallowed_ip(ip)
            {
                return Err(format!("disallowed unsubscribe IP '{ip}'"));
            }
        }
        Some(Host::Ipv4(v4)) => {
            if is_disallowed_ip(IpAddr::V4(v4)) {
                return Err(format!("disallowed unsubscribe IPv4 '{v4}'"));
            }
        }
        Some(Host::Ipv6(v6)) => {
            if is_disallowed_ip(IpAddr::V6(v6)) {
                return Err(format!("disallowed unsubscribe IPv6 '{v6}'"));
            }
        }
        None => return Err("unsubscribe URL missing host".to_owned()),
    }

    Ok(parsed.to_string())
}

fn extract_rfc2369_entries(raw: &str) -> Vec<String> {
    let mut entries = Vec::new();
    let mut rest = raw;
    while let Some(start) = rest.find('<') {
        let after_start = &rest[start + 1..];
        let Some(end) = after_start.find('>') else {
            break;
        };
        let raw_candidate = &after_start[..end];
        if !raw_candidate
            .chars()
            .any(|c| matches!(c, '\r' | '\n' | '\0') || c.is_ascii_control())
        {
            let trimmed = raw_candidate.trim();
            if !trimmed.is_empty() {
                entries.push(trimmed.to_owned());
            }
        }
        rest = &after_start[end + 1..];
    }

    if entries.is_empty() && !raw.contains('<') {
        for part in raw.split(',') {
            if part
                .chars()
                .any(|c| matches!(c, '\r' | '\n' | '\0') || c.is_ascii_control())
            {
                continue;
            }
            let trimmed = part.trim();
            if !trimmed.is_empty() {
                entries.push(trimmed.to_owned());
            }
        }
    }
    entries
}

fn percent_decode_ascii(input: &str) -> Option<String> {
    let bytes = input.as_bytes();
    let mut out = Vec::with_capacity(bytes.len());
    let mut i = 0;
    while i < bytes.len() {
        if bytes[i] == b'%' {
            if i + 2 >= bytes.len() {
                return None;
            }
            let hi = (bytes[i + 1] as char).to_digit(16)?;
            let lo = (bytes[i + 2] as char).to_digit(16)?;
            let decoded = ((hi << 4) | lo) as u8;
            if decoded.is_ascii_control() {
                return None;
            }
            out.push(decoded);
            i += 3;
        } else {
            if bytes[i].is_ascii_control() {
                return None;
            }
            out.push(bytes[i]);
            i += 1;
        }
    }
    String::from_utf8(out).ok()
}

fn is_valid_single_email(addr: &str) -> bool {
    if addr.is_empty()
        || addr.chars().any(|c| {
            c.is_ascii_control()
                || c.is_whitespace()
                || matches!(c, ',' | ';' | '<' | '>' | '"' | '\\')
        })
    {
        return false;
    }
    let mut parts = addr.split('@');
    let Some(local) = parts.next() else {
        return false;
    };
    let Some(domain) = parts.next() else {
        return false;
    };
    if parts.next().is_some() || local.is_empty() || domain.is_empty() || !domain.contains('.') {
        return false;
    }
    let labels: Vec<&str> = domain.split('.').collect();
    if labels.iter().any(|l| {
        l.is_empty()
            || l.starts_with('-')
            || l.ends_with('-')
            || !l.chars().all(|c| c.is_ascii_alphanumeric() || c == '-')
    }) {
        return false;
    }
    labels.last().is_some_and(|tld| tld.len() >= 2)
}

fn parse_sanitized_mailto(entry: &str) -> Option<String> {
    if entry.chars().any(|c| c.is_ascii_control()) {
        return None;
    }
    let trimmed = entry.trim();
    if trimmed.len() < 7 || !trimmed[..7].eq_ignore_ascii_case("mailto:") {
        return None;
    }
    let after_scheme = &trimmed[7..];
    let raw_path = after_scheme.split('?').next().unwrap_or("");
    let decoded = percent_decode_ascii(raw_path)?;
    let addr = decoded.trim();
    if !is_valid_single_email(addr) {
        return None;
    }
    Some(format!("mailto:{addr}"))
}

/// Parses RFC 2369 `List-Unsubscribe` and RFC 8058 `List-Unsubscribe-Post` headers.
pub fn parse_list_unsubscribe_headers(
    list_unsubscribe: Option<&str>,
    list_unsubscribe_post: Option<&str>,
) -> UnsubscribeInfo {
    let Some(raw) = list_unsubscribe.map(str::trim).filter(|s| !s.is_empty()) else {
        return UnsubscribeInfo::default();
    };

    let mut https_url: Option<String> = None;
    let mut mailto: Option<String> = None;

    for entry in extract_rfc2369_entries(raw) {
        let lower = entry.to_ascii_lowercase();
        if https_url.is_none() && lower.starts_with("https://") {
            if let Ok(valid) = validate_public_https_url(&entry) {
                https_url = Some(valid);
            }
        } else if mailto.is_none()
            && lower.starts_with("mailto:")
            && let Some(canonical) = parse_sanitized_mailto(&entry)
        {
            mailto = Some(canonical);
        }
    }

    let one_click = https_url.is_some()
        && list_unsubscribe_post.is_some_and(|post| {
            post.split(|c: char| c == ';' || c == ',' || c.is_ascii_whitespace())
                .any(|tok| tok.eq_ignore_ascii_case("list-unsubscribe=one-click"))
        });

    UnsubscribeInfo {
        https_url,
        mailto,
        one_click,
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::net::Ipv6Addr;

    #[test]
    fn parses_rfc2369_https_and_mailto_with_rfc8058_one_click() {
        let info = parse_list_unsubscribe_headers(
            Some(
                "<mailto:unsub@news.example.com?subject=unsubscribe>, <https://news.example.com/unsub?id=42>",
            ),
            Some("List-Unsubscribe=One-Click"),
        );
        assert_eq!(
            info.https_url.as_deref(),
            Some("https://news.example.com/unsub?id=42")
        );
        assert_eq!(
            info.mailto.as_deref(),
            Some("mailto:unsub@news.example.com")
        );
        assert!(info.one_click);
    }

    #[test]
    fn one_click_is_case_insensitive_and_requires_valid_public_https_url() {
        let case_insensitive = parse_list_unsubscribe_headers(
            Some("<https://list.example.org/optout>"),
            Some("list-unsubscribe=one-click"),
        );
        assert!(case_insensitive.one_click);

        let mailto_only = parse_list_unsubscribe_headers(
            Some("<mailto:optout@list.example.org>"),
            Some("List-Unsubscribe=One-Click"),
        );
        assert_eq!(mailto_only.https_url, None);
        assert_eq!(
            mailto_only.mailto.as_deref(),
            Some("mailto:optout@list.example.org")
        );
        assert!(!mailto_only.one_click);

        let private_https = parse_list_unsubscribe_headers(
            Some("<https://127.0.0.1/unsub>, <mailto:optout@list.example.org>"),
            Some("List-Unsubscribe=One-Click"),
        );
        assert_eq!(private_https.https_url, None);
        assert_eq!(
            private_https.mailto.as_deref(),
            Some("mailto:optout@list.example.org")
        );
        assert!(!private_https.one_click);

        let wrong_post_value = parse_list_unsubscribe_headers(
            Some("<https://list.example.org/optout>"),
            Some("List-Unsubscribe=Manual"),
        );
        assert_eq!(
            wrong_post_value.https_url.as_deref(),
            Some("https://list.example.org/optout")
        );
        assert!(!wrong_post_value.one_click);
    }

    #[test]
    fn skips_invalid_http_and_private_urls_and_picks_first_valid_public_https() {
        let info = parse_list_unsubscribe_headers(
            Some(
                "<http://insecure.example.com/unsub>, <https://localhost/unsub>, <https://valid.example.com/unsub>",
            ),
            None,
        );
        assert_eq!(
            info.https_url.as_deref(),
            Some("https://valid.example.com/unsub")
        );
        assert!(!info.one_click);
    }

    #[test]
    fn validate_public_https_url_rejects_ssrf_targets() {
        let rejected = [
            "http://example.com/unsub",
            "javascript:alert(1)",
            "https://user:pass@example.com/unsub",
            "https://user@example.com/unsub",
            "https://localhost/unsub",
            "https://LOCALHOST:8443/unsub",
            "https://api.localhost/unsub",
            "https://printer.local/unsub",
            "https://metadata.internal/unsub",
            "https://127.0.0.1/unsub",
            "https://10.0.0.5/unsub",
            "https://172.16.0.1/unsub",
            "https://192.168.1.1/unsub",
            "https://169.254.169.254/latest/meta-data",
            "https://100.64.0.1/unsub",
            "https://0.0.0.0/unsub",
            "https://224.0.0.1/unsub",
            "https://192.0.2.1/unsub",
            "https://[::1]/unsub",
            "https://[fe80::1]/unsub",
            "https://[fc00::1]/unsub",
            "https://[fd12:3456::1]/unsub",
            "https://[::ffff:127.0.0.1]/unsub",
            "https://[::ffff:10.0.0.1]/unsub",
            "https://[::]/unsub",
            "https://[ff02::1]/unsub",
            "https://[2001:db8::1]/unsub",
        ];
        for raw in rejected {
            assert!(
                validate_public_https_url(raw).is_err(),
                "expected SSRF guard to reject {raw}"
            );
        }
    }

    #[test]
    fn validate_public_https_url_accepts_public_hosts_and_public_ips() {
        let accepted = [
            "https://newsletter.example.com/unsubscribe?token=abc",
            "https://1.1.1.1/unsubscribe",
            "https://[2606:4700:4700::1111]/unsubscribe",
        ];
        for raw in accepted {
            assert!(
                validate_public_https_url(raw).is_ok(),
                "expected SSRF guard to accept {raw}"
            );
        }
    }

    #[test]
    fn is_disallowed_ip_covers_cgnat_and_ipv4_mapped_ipv6() {
        assert!(is_disallowed_ip(IpAddr::V4(Ipv4Addr::new(100, 64, 0, 1))));
        assert!(is_disallowed_ip(IpAddr::V4(Ipv4Addr::new(
            100, 127, 255, 254
        ))));
        assert!(!is_disallowed_ip(IpAddr::V4(Ipv4Addr::new(
            100, 63, 255, 255
        ))));
        assert!(!is_disallowed_ip(IpAddr::V4(Ipv4Addr::new(100, 128, 0, 1))));

        let mapped_private = IpAddr::V6("::ffff:192.168.1.10".parse::<Ipv6Addr>().unwrap());
        assert!(is_disallowed_ip(mapped_private));

        let mapped_public = IpAddr::V6("::ffff:8.8.8.8".parse::<Ipv6Addr>().unwrap());
        assert!(!is_disallowed_ip(mapped_public));
    }

    #[test]
    fn is_disallowed_ip_blocks_nat64_ipv4_compat_ipv4_translated_and_discard() {
        let blocked = [
            // NAT64 well-known prefix 64:ff9b::/96 wrapping private/loopback/link-local IPv4
            "64:ff9b::127.0.0.1",
            "64:ff9b::169.254.169.254",
            "64:ff9b::10.0.0.1",
            // NAT64 local-use prefix 64:ff9b:1::/48
            "64:ff9b:1::1",
            "64:ff9b:1::8.8.8.8",
            // Deprecated IPv4-compatible ::/96
            "::127.0.0.1",
            "::192.168.1.1",
            // IPv4-translated ::ffff:0:0:0/96
            "::ffff:0:127.0.0.1",
            "::ffff:0:10.0.0.1",
            // Discard-only 0100::/64
            "100::1",
        ];
        for raw in blocked {
            let ip = IpAddr::V6(raw.parse::<Ipv6Addr>().unwrap());
            assert!(is_disallowed_ip(ip), "expected {raw} to be disallowed");
        }

        // Public NAT64 well-known and IPv4-translated wrapping public IPv4 should be allowed
        let allowed = ["64:ff9b::8.8.8.8", "::ffff:0:1.1.1.1"];
        for raw in allowed {
            let ip = IpAddr::V6(raw.parse::<Ipv6Addr>().unwrap());
            assert!(!is_disallowed_ip(ip), "expected {raw} to be allowed");
        }
    }

    #[test]
    fn one_click_requires_exact_rfc8058_token_match() {
        let disabled = parse_list_unsubscribe_headers(
            Some("<https://list.example.org/optout>"),
            Some("List-Unsubscribe=One-Click-Disabled"),
        );
        assert!(!disabled.one_click);

        let prefixed = parse_list_unsubscribe_headers(
            Some("<https://list.example.org/optout>"),
            Some("X-List-Unsubscribe=One-Click"),
        );
        assert!(!prefixed.one_click);

        let multi_token = parse_list_unsubscribe_headers(
            Some("<https://list.example.org/optout>"),
            Some("foo=bar; List-Unsubscribe=One-Click, baz=1"),
        );
        assert!(multi_token.one_click);
    }

    #[test]
    fn mailto_rejects_crlf_and_multi_recipient_and_stores_canonical_address() {
        let crlf_angle = parse_list_unsubscribe_headers(
            Some("<mailto:unsub@news.example.com?subject=ok\r\nBcc:evil@attacker.test>"),
            None,
        );
        assert_eq!(crlf_angle.mailto, None);

        let crlf_raw = parse_list_unsubscribe_headers(
            Some("mailto:unsub@news.example.com\r\nBcc:evil@attacker.test"),
            None,
        );
        assert_eq!(crlf_raw.mailto, None);

        let multi = parse_list_unsubscribe_headers(Some("<mailto:a@b.com,c@d.com>"), None);
        assert_eq!(multi.mailto, None);

        let semicolon = parse_list_unsubscribe_headers(Some("<mailto:a@b.com;c@d.com>"), None);
        assert_eq!(semicolon.mailto, None);

        let valid = parse_list_unsubscribe_headers(
            Some("<mailto:unsub@news.example.com?subject=unsubscribe>"),
            None,
        );
        assert_eq!(
            valid.mailto.as_deref(),
            Some("mailto:unsub@news.example.com")
        );

        let percent_encoded = parse_list_unsubscribe_headers(
            Some("<mailto:unsub%40news.example.com?subject=bye>"),
            None,
        );
        assert_eq!(
            percent_encoded.mailto.as_deref(),
            Some("mailto:unsub@news.example.com")
        );
    }
}
