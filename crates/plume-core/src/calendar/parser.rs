use regex::Regex;
use std::sync::OnceLock;
use url::Url;

use super::datetime::{
    canonicalize_tzid, is_date_only_literal, parse_ics_datetime, parse_ics_duration,
};
use super::{CalendarAttendee, CalendarInvite, CalendarRsvpStatus, MAX_RAW_ICS_BYTES};

// ---------------------------------------------------------------------------
// Internal parsing helpers
// ---------------------------------------------------------------------------

pub(super) fn extract_calendar_blocks_for_parsing(input: &str) -> Vec<String> {
    let lower = input.to_ascii_lowercase();
    let begin_marker = "begin:vcalendar";
    let end_marker = "end:vcalendar";

    let mut blocks = Vec::new();
    let mut cursor = 0usize;

    while let Some(rel_start) = lower[cursor..].find(begin_marker) {
        let start = cursor + rel_start;
        let search_after = start + begin_marker.len();
        if let Some(rel_end) = lower[search_after..].find(end_marker) {
            let end = search_after + rel_end + end_marker.len();
            blocks.push(input[start..end].to_owned());
            cursor = end;
        } else {
            // Gracefully handle truncated VCALENDAR reaching EOF.
            blocks.push(input[start..].to_owned());
            break;
        }
    }

    blocks
}

pub(super) fn normalize_and_cap_raw_ics(raw: &str) -> String {
    let trimmed = raw.trim_start_matches('\u{FEFF}').trim();
    if trimmed.len() > MAX_RAW_ICS_BYTES {
        return String::new();
    }

    let normalized = trimmed
        .replace("\r\n", "\n")
        .replace('\r', "\n")
        .replace('\n', "\r\n");

    if normalized.len() <= MAX_RAW_ICS_BYTES {
        normalized
    } else {
        String::new()
    }
}

pub(super) fn unfold_ics_lines(raw: &str) -> Vec<String> {
    let normalized = raw
        .trim_start_matches('\u{FEFF}')
        .replace("\r\n", "\n")
        .replace('\r', "\n");

    let mut lines: Vec<String> = Vec::new();
    for line in normalized.split('\n') {
        if let Some(rest) = line.strip_prefix(' ').or_else(|| line.strip_prefix('\t')) {
            if let Some(last) = lines.last_mut() {
                last.push_str(rest);
            } else {
                lines.push(rest.to_owned());
            }
        } else if !line.is_empty() {
            lines.push(line.to_owned());
        }
    }
    lines
}

struct ContentLine {
    name: String,
    params: Vec<(String, String)>,
    value: String,
}

impl ContentLine {
    fn param(&self, key: &str) -> Option<&str> {
        self.params
            .iter()
            .find(|(k, _)| k.eq_ignore_ascii_case(key))
            .map(|(_, v)| v.as_str())
    }
}

fn parse_content_line(line: &str) -> Option<ContentLine> {
    let mut in_quotes = false;
    let mut colon_idx = None;

    for (idx, ch) in line.char_indices() {
        match ch {
            '"' => in_quotes = !in_quotes,
            ':' if !in_quotes => {
                colon_idx = Some(idx);
                break;
            }
            _ => {}
        }
    }

    let colon_idx = colon_idx?;
    let head = &line[..colon_idx];
    let value = line[colon_idx + 1..].to_owned();

    let segments = split_outside_quotes(head, ';');
    let name = segments.first()?.trim().to_ascii_uppercase();
    if name.is_empty() {
        return None;
    }

    let mut params = Vec::new();
    for seg in segments.iter().skip(1) {
        if let Some(eq_idx) = seg.find('=') {
            let p_name = seg[..eq_idx].trim().to_ascii_uppercase();
            let raw_val = seg[eq_idx + 1..].trim();
            let p_val = unquote_param(raw_val);
            if !p_name.is_empty() {
                params.push((p_name, p_val));
            }
        }
    }

    Some(ContentLine {
        name,
        params,
        value,
    })
}

fn split_outside_quotes(input: &str, sep: char) -> Vec<String> {
    let mut parts = Vec::new();
    let mut current = String::new();
    let mut in_quotes = false;

    for ch in input.chars() {
        match ch {
            '"' => {
                in_quotes = !in_quotes;
                current.push(ch);
            }
            c if c == sep && !in_quotes => {
                parts.push(std::mem::take(&mut current));
            }
            _ => current.push(ch),
        }
    }
    parts.push(current);
    parts
}

fn unquote_param(raw: &str) -> String {
    let trimmed = raw.trim();
    if trimmed.len() >= 2 && trimmed.starts_with('"') && trimmed.ends_with('"') {
        trimmed[1..trimmed.len() - 1].to_owned()
    } else {
        trimmed.to_owned()
    }
}

fn unescape_ics_text(raw: &str) -> String {
    let mut out = String::with_capacity(raw.len());
    let mut chars = raw.chars();
    while let Some(ch) = chars.next() {
        if ch == '\\' {
            match chars.next() {
                Some('n') | Some('N') => out.push('\n'),
                Some('\\') => out.push('\\'),
                Some(',') => out.push(','),
                Some(';') => out.push(';'),
                Some(other) => {
                    out.push('\\');
                    out.push(other);
                }
                None => out.push('\\'),
            }
        } else {
            out.push(ch);
        }
    }
    out
}

pub(super) fn escape_ics_text(raw: &str) -> String {
    let mut out = String::with_capacity(raw.len());
    for ch in raw.chars() {
        match ch {
            '\0' | '\r' => {}
            '\n' => out.push_str("\\n"),
            '\\' => out.push_str("\\\\"),
            ';' => out.push_str("\\;"),
            ',' => out.push_str("\\,"),
            c if c.is_control() => {}
            c => out.push(c),
        }
    }
    out
}

pub(super) fn sanitize_ics_single_line(raw: &str) -> String {
    raw.chars()
        .filter(|c| !matches!(c, '\r' | '\n' | '\0') && !c.is_control())
        .collect::<String>()
        .trim()
        .to_owned()
}

pub(super) fn sanitize_ics_param_value(raw: &str) -> String {
    sanitize_ics_single_line(raw).replace('"', "'")
}

pub(super) fn sanitize_ics_tzid(raw: &str) -> String {
    raw.chars()
        .filter(|c| !matches!(c, '"' | ';' | ':' | '\r' | '\n' | '\0') && !c.is_control())
        .collect::<String>()
        .trim()
        .to_owned()
}

pub(super) fn strip_mailto(raw: &str) -> String {
    let trimmed = raw.trim();
    if trimmed.len() >= 7 && trimmed[..7].eq_ignore_ascii_case("mailto:") {
        trimmed[7..].trim().to_owned()
    } else {
        trimmed.to_owned()
    }
}

pub(super) fn validate_single_email(raw: &str) -> Option<String> {
    let cleaned = strip_mailto(raw);
    if cleaned.is_empty() {
        return None;
    }
    if cleaned
        .chars()
        .any(|c| c.is_whitespace() || c.is_control() || matches!(c, ',' | ';' | '?' | '<' | '>'))
    {
        return None;
    }
    let (local, domain) = cleaned.split_once('@')?;
    if local.is_empty() || domain.is_empty() || domain.contains('@') {
        return None;
    }
    Some(cleaned)
}

#[derive(Default)]
struct VEventBuilder {
    uid: String,
    summary: String,
    description: Option<String>,
    location: Option<String>,
    explicit_conference_url: Option<String>,
    url_prop: Option<String>,
    organizer_name: Option<String>,
    organizer_email: Option<String>,
    attendees: Vec<CalendarAttendee>,
    start_raw: String,
    end_raw: Option<String>,
    start_tzid: Option<String>,
    end_tzid: Option<String>,
    start_is_date: bool,
    duration_secs: Option<i64>,
    status: Option<String>,
    rrule: Option<String>,
    sequence: Option<u32>,
}

impl VEventBuilder {
    fn build(
        self,
        calendar_method: Option<&str>,
        calendar_tz: Option<&str>,
        raw_ics: &str,
    ) -> Option<CalendarInvite> {
        let summary_trimmed = self.summary.trim().to_owned();
        let start_trimmed = self.start_raw.trim().to_owned();

        // Ignore events lacking both SUMMARY and DTSTART.
        if summary_trimmed.is_empty() && start_trimmed.is_empty() {
            return None;
        }

        let start_parsed = if start_trimmed.is_empty() {
            None
        } else {
            parse_ics_datetime(
                &start_trimmed,
                self.start_tzid.as_deref().or(calendar_tz),
                self.start_is_date,
            )
        };

        let is_all_day = self.start_is_date
            || start_parsed.as_ref().is_some_and(|p| p.is_all_day)
            || is_date_only_literal(&start_trimmed);

        let start_ts = start_parsed.as_ref().map(|p| p.epoch_secs);

        let end_parsed = self.end_raw.as_deref().and_then(|raw| {
            let trimmed = raw.trim();
            if trimmed.is_empty() {
                None
            } else {
                parse_ics_datetime(
                    trimmed,
                    self.end_tzid
                        .as_deref()
                        .or(self.start_tzid.as_deref())
                        .or(calendar_tz),
                    is_all_day,
                )
            }
        });

        let end_ts = end_parsed.as_ref().map(|p| p.epoch_secs).or_else(|| {
            match (start_ts, self.duration_secs) {
                (Some(s), Some(dur)) if dur > 0 => Some(s.saturating_add(dur)),
                _ => None,
            }
        });

        let timezone = self
            .start_tzid
            .or_else(|| {
                if start_trimmed.ends_with('Z') || start_trimmed.ends_with('z') {
                    Some("UTC".to_owned())
                } else {
                    calendar_tz.map(str::to_owned)
                }
            })
            .map(|tz| canonicalize_tzid(&tz))
            .filter(|s| !s.is_empty());

        let conference_url = resolve_conference_url(
            self.explicit_conference_url.as_deref(),
            self.url_prop.as_deref(),
            self.location.as_deref(),
            self.description.as_deref(),
        );

        Some(CalendarInvite {
            uid: self.uid.trim().to_owned(),
            summary: summary_trimmed,
            description: self.description.filter(|s| !s.trim().is_empty()),
            location: self.location.filter(|s| !s.trim().is_empty()),
            conference_url,
            organizer_name: self.organizer_name.filter(|s| !s.trim().is_empty()),
            organizer_email: self.organizer_email.filter(|s| !s.trim().is_empty()),
            attendees: self.attendees,
            start_raw: start_trimmed,
            end_raw: self.end_raw.filter(|s| !s.trim().is_empty()),
            start_ts,
            end_ts,
            timezone,
            is_all_day,
            method: calendar_method.map(str::to_owned),
            status: self.status.filter(|s| !s.trim().is_empty()),
            rrule: self.rrule.filter(|s| !s.trim().is_empty()),
            sequence: self.sequence,
            raw_ics: raw_ics.to_owned(),
        })
    }
}

pub(super) fn parse_vcalendar_lines(
    lines: &[String],
    normalized_raw: &str,
    out: &mut Vec<CalendarInvite>,
) {
    let mut calendar_method: Option<String> = None;
    let mut calendar_tz: Option<String> = None;
    let mut component_stack: Vec<String> = Vec::new();
    let mut current_event: Option<VEventBuilder> = None;

    for raw_line in lines {
        let Some(prop) = parse_content_line(raw_line) else {
            continue;
        };

        if prop.name == "BEGIN" {
            let comp = prop.value.trim().to_ascii_uppercase();
            if comp == "VEVENT" && current_event.is_none() {
                current_event = Some(VEventBuilder::default());
            }
            component_stack.push(comp);
            continue;
        }

        if prop.name == "END" {
            let comp = prop.value.trim().to_ascii_uppercase();
            if comp == "VEVENT"
                && let Some(builder) = current_event.take()
                && let Some(invite) = builder.build(
                    calendar_method.as_deref(),
                    calendar_tz.as_deref(),
                    normalized_raw,
                )
            {
                out.push(invite);
            }
            if let Some(pos) = component_stack.iter().rposition(|c| c == &comp) {
                component_stack.truncate(pos);
            }
            continue;
        }

        let active_comp = component_stack.last().map(String::as_str);

        if active_comp == Some("VCALENDAR") || active_comp.is_none() {
            match prop.name.as_str() {
                "METHOD" => {
                    let m = prop.value.trim().to_ascii_uppercase();
                    if !m.is_empty() {
                        calendar_method = Some(m);
                    }
                }
                "X-WR-TIMEZONE" => {
                    let tz = prop.value.trim().to_owned();
                    if !tz.is_empty() {
                        calendar_tz = Some(tz);
                    }
                }
                _ => {}
            }
            continue;
        }

        // Only apply properties directly belonging to VEVENT (ignore nested VALARM, etc.).
        if active_comp != Some("VEVENT") {
            continue;
        }

        let Some(ev) = current_event.as_mut() else {
            continue;
        };

        match prop.name.as_str() {
            "UID" => ev.uid = prop.value.trim().to_owned(),
            "SUMMARY" => ev.summary = unescape_ics_text(prop.value.trim()),
            "DESCRIPTION" => {
                let text = unescape_ics_text(&prop.value);
                if !text.trim().is_empty() {
                    ev.description = Some(text);
                }
            }
            "LOCATION" => {
                let text = unescape_ics_text(prop.value.trim());
                if !text.trim().is_empty() {
                    ev.location = Some(text);
                }
            }
            "URL" => {
                let val = prop.value.trim().to_owned();
                if !val.is_empty() {
                    ev.url_prop = Some(val);
                }
            }
            "X-GOOGLE-CONFERENCE" | "X-MICROSOFT-SKYPETEAMSMEETINGURL" | "X-ZOOM-URL" => {
                if ev.explicit_conference_url.is_none() {
                    let val = prop.value.trim().to_owned();
                    if !val.is_empty() {
                        ev.explicit_conference_url = Some(val);
                    }
                }
            }
            "ORGANIZER" => {
                if let Some(email) = validate_single_email(&prop.value) {
                    ev.organizer_email = Some(email);
                }
                if let Some(cn) = prop.param("CN") {
                    let name = unescape_ics_text(cn.trim());
                    if !name.is_empty() {
                        ev.organizer_name = Some(name);
                    }
                }
            }
            "ATTENDEE" => {
                let email = strip_mailto(&prop.value);
                if !email.is_empty() {
                    let name = prop
                        .param("CN")
                        .map(|cn| unescape_ics_text(cn.trim()))
                        .filter(|s| !s.is_empty());
                    let status = prop
                        .param("PARTSTAT")
                        .map(CalendarRsvpStatus::from_ics_partstat)
                        .unwrap_or(CalendarRsvpStatus::NeedsAction);
                    let role = prop
                        .param("ROLE")
                        .map(|r| r.trim().to_ascii_uppercase())
                        .filter(|s| !s.is_empty());
                    ev.attendees.push(CalendarAttendee {
                        name,
                        email,
                        status,
                        role,
                    });
                }
            }
            "DTSTART" => {
                ev.start_raw = prop.value.trim().to_owned();
                if prop
                    .param("VALUE")
                    .is_some_and(|v| v.eq_ignore_ascii_case("DATE"))
                {
                    ev.start_is_date = true;
                }
                if let Some(tzid) = prop.param("TZID") {
                    let trimmed = tzid.trim();
                    if !trimmed.is_empty() {
                        ev.start_tzid = Some(trimmed.to_owned());
                    }
                }
            }
            "DTEND" => {
                let val = prop.value.trim().to_owned();
                if !val.is_empty() {
                    ev.end_raw = Some(val);
                }
                if let Some(tzid) = prop.param("TZID") {
                    let trimmed = tzid.trim();
                    if !trimmed.is_empty() {
                        ev.end_tzid = Some(trimmed.to_owned());
                    }
                }
            }
            "DURATION" => {
                ev.duration_secs = parse_ics_duration(prop.value.trim());
            }
            "STATUS" => {
                let val = prop.value.trim().to_ascii_uppercase();
                if !val.is_empty() {
                    ev.status = Some(val);
                }
            }
            "RRULE" => {
                let val = prop.value.trim().to_owned();
                if !val.is_empty() {
                    ev.rrule = Some(val);
                }
            }
            "SEQUENCE" => {
                ev.sequence = prop.value.trim().parse::<u32>().ok();
            }
            _ => {}
        }
    }

    // Flush a truncated VEVENT if EOF was reached before END:VEVENT.
    if let Some(builder) = current_event.take()
        && let Some(invite) = builder.build(
            calendar_method.as_deref(),
            calendar_tz.as_deref(),
            normalized_raw,
        )
    {
        out.push(invite);
    }
}

// ---------------------------------------------------------------------------
// Conference URL extraction & validation
// ---------------------------------------------------------------------------

pub(super) fn validate_http_url(raw: &str) -> Option<String> {
    let cleaned = raw
        .trim()
        .trim_matches(['<', '>', '"', '\''])
        .trim_end_matches([')', ']', '}', '.', ',', ';', '!']);

    if cleaned.is_empty() {
        return None;
    }

    let parsed = Url::parse(cleaned).ok()?;
    let scheme = parsed.scheme();
    if !scheme.eq_ignore_ascii_case("https") && !scheme.eq_ignore_ascii_case("http") {
        return None;
    }
    if !parsed.username().is_empty() || parsed.password().is_some() {
        return None;
    }
    let host = parsed.host_str()?;
    if host.is_empty() {
        return None;
    }
    Some(parsed.as_str().to_owned())
}

fn conference_url_regex() -> &'static Regex {
    static RE: OnceLock<Regex> = OnceLock::new();
    RE.get_or_init(|| {
        Regex::new(
            r#"(?i)https?://(?:[a-z0-9-]+\.)?(?:zoom\.us|meet\.google\.com|teams\.microsoft\.com|teams\.live\.com|webex\.com|vc\.feishu\.cn|feishu\.cn|larksuite\.com|meeting\.dingtalk\.com|dingtalk\.com|meeting\.tencent\.com|voovmeeting\.com)/[^\s<>"'\)\]]+"#,
        )
        .expect("valid conference URL regex")
    })
}

fn extract_conference_link_from_text(text: &str) -> Option<String> {
    for mat in conference_url_regex().find_iter(text) {
        if let Some(valid) = validate_http_url(mat.as_str()) {
            return Some(valid);
        }
    }
    None
}

fn resolve_conference_url(
    explicit_conference_url: Option<&str>,
    url_prop: Option<&str>,
    location: Option<&str>,
    description: Option<&str>,
) -> Option<String> {
    if let Some(raw) = explicit_conference_url
        && let Some(valid) = validate_http_url(raw)
    {
        return Some(valid);
    }

    if let Some(raw) = url_prop
        && let Some(valid) = validate_http_url(raw)
    {
        return Some(valid);
    }

    if let Some(loc) = location {
        if let Some(valid) = extract_conference_link_from_text(loc) {
            return Some(valid);
        }
        // If the entire LOCATION field is an explicit http/https URL, accept it.
        if !loc.contains(char::is_whitespace)
            && let Some(valid) = validate_http_url(loc)
        {
            return Some(valid);
        }
    }

    if let Some(desc) = description
        && let Some(valid) = extract_conference_link_from_text(desc)
    {
        return Some(valid);
    }

    None
}
