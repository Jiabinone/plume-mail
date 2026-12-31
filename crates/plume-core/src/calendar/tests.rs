use super::datetime::days_from_civil;
use super::parser::validate_http_url;
use super::*;

#[test]
fn parses_unfolded_quoted_params_and_chinese_utf8() {
    let ics = concat!(
        "BEGIN:VCALENDAR\r\n",
        "VERSION:2.0\r\n",
        "METHOD:REQUEST\r\n",
        "BEGIN:VEVENT\r\n",
        "UID:evt-utf8-001@plume.local\r\n",
        "DTSTART;TZID=Asia/Shanghai:20260515T140000\r\n",
        "DTEND;TZID=Asia/Shanghai:20260515T153000\r\n",
        "SUMMARY:Q2 产品设计评审\r\n",
        " （Atelier 视觉定稿）\r\n",
        "LOCATION:上海总部 12F\\, 会议室 A\\; 线上同步\r\n",
        "DESCRIPTION:议程：\\n1. 评审初稿\\n2. 确认排期\\\\里程碑\r\n",
        "\t\\n会议链接：https://vc.feishu.cn/j/884129300\r\n",
        "ORGANIZER;CN=\"Lin, Zhiyao: Design\":mailto:lin@acme.dev\r\n",
        "ATTENDEE;CN=\"陈默\";PARTSTAT=ACCEPTED;ROLE=REQ-PARTICIPANT:mailto:chen@acme.dev\r\n",
        "ATTENDEE;CN=\"Alex, Wu\";PARTSTAT=TENTATIVE;ROLE=OPT-PARTICIPANT:MAILTO:alex@acme.dev\r\n",
        "STATUS:CONFIRMED\r\n",
        "SEQUENCE:2\r\n",
        "BEGIN:VALARM\r\n",
        "ACTION:DISPLAY\r\n",
        "SUMMARY:Reminder should not overwrite event summary\r\n",
        "DESCRIPTION:Alarm description should be ignored\r\n",
        "END:VALARM\r\n",
        "END:VEVENT\r\n",
        "END:VCALENDAR\r\n"
    );

    let invites = parse_calendar_invites(ics);
    assert_eq!(invites.len(), 1);
    let ev = &invites[0];
    assert_eq!(ev.uid, "evt-utf8-001@plume.local");
    assert_eq!(ev.summary, "Q2 产品设计评审（Atelier 视觉定稿）");
    assert_eq!(
        ev.location.as_deref(),
        Some("上海总部 12F, 会议室 A; 线上同步")
    );
    assert_eq!(
        ev.description.as_deref(),
        Some(
            "议程：\n1. 评审初稿\n2. 确认排期\\里程碑\n会议链接：https://vc.feishu.cn/j/884129300"
        )
    );
    assert_eq!(
        ev.conference_url.as_deref(),
        Some("https://vc.feishu.cn/j/884129300")
    );
    assert_eq!(ev.organizer_name.as_deref(), Some("Lin, Zhiyao: Design"));
    assert_eq!(ev.organizer_email.as_deref(), Some("lin@acme.dev"));
    assert_eq!(ev.attendees.len(), 2);
    assert_eq!(ev.attendees[0].name.as_deref(), Some("陈默"));
    assert_eq!(ev.attendees[0].email, "chen@acme.dev");
    assert_eq!(ev.attendees[0].status, CalendarRsvpStatus::Accepted);
    assert_eq!(ev.attendees[0].role.as_deref(), Some("REQ-PARTICIPANT"));
    assert_eq!(ev.attendees[1].name.as_deref(), Some("Alex, Wu"));
    assert_eq!(ev.attendees[1].email, "alex@acme.dev");
    assert_eq!(ev.attendees[1].status, CalendarRsvpStatus::Tentative);
    assert_eq!(ev.method.as_deref(), Some("REQUEST"));
    assert_eq!(ev.status.as_deref(), Some("CONFIRMED"));
    assert_eq!(ev.sequence, Some(2));
    assert_eq!(ev.timezone.as_deref(), Some("Asia/Shanghai"));
    assert!(!ev.is_all_day);

    // 2026-05-15 14:00:00 +08:00 == 2026-05-15 06:00:00 UTC
    let expected_start = days_from_civil(2026, 5, 15) * SECONDS_PER_DAY + 6 * 3600;
    let expected_end = expected_start + 5400;
    assert_eq!(ev.start_ts, Some(expected_start));
    assert_eq!(ev.end_ts, Some(expected_end));
    assert!(ev.raw_ics.contains("\r\n"));
}

#[test]
fn parses_utc_z_all_day_and_rrule() {
    let ics = "\
BEGIN:VCALENDAR
VERSION:2.0
BEGIN:VEVENT
UID:utc-weekly@plume.local
DTSTART:20260601T090000Z
DTEND:20260601T100000Z
SUMMARY:Weekly Sync
RRULE:FREQ=WEEKLY;BYDAY=MO
END:VEVENT
BEGIN:VEVENT
UID:all-day-001@plume.local
DTSTART;VALUE=DATE:20260704
DTEND;VALUE=DATE:20260705
SUMMARY:Company Holiday
END:VEVENT
END:VCALENDAR";

    let invites = parse_calendar_invites(ics);
    assert_eq!(invites.len(), 2);

    let weekly = &invites[0];
    assert_eq!(weekly.timezone.as_deref(), Some("UTC"));
    assert!(!weekly.is_all_day);
    assert_eq!(weekly.rrule.as_deref(), Some("FREQ=WEEKLY;BYDAY=MO"));
    let expected_weekly = days_from_civil(2026, 6, 1) * SECONDS_PER_DAY + 9 * 3600;
    assert_eq!(weekly.start_ts, Some(expected_weekly));
    assert_eq!(weekly.end_ts, Some(expected_weekly + 3600));

    let holiday = &invites[1];
    assert!(holiday.is_all_day);
    assert_eq!(
        holiday.start_ts,
        Some(days_from_civil(2026, 7, 4) * SECONDS_PER_DAY)
    );
    assert_eq!(
        holiday.end_ts,
        Some(days_from_civil(2026, 7, 5) * SECONDS_PER_DAY)
    );
}

#[test]
fn extracts_conference_url_and_rejects_unsafe_schemes() {
    let unsafe_ics = "\
BEGIN:VCALENDAR
BEGIN:VEVENT
UID:unsafe-1
DTSTART:20260520T100000Z
SUMMARY:Malicious Link Test
URL:javascript:alert(1)
X-GOOGLE-CONFERENCE:data:text/html,<script>alert(1)</script>
LOCATION:javascript:void(0)
DESCRIPTION:Join safely at https://meet.google.com/abc-defg-hij).
END:VEVENT
END:VCALENDAR";

    let invites = parse_calendar_invites(unsafe_ics);
    assert_eq!(invites.len(), 1);
    assert_eq!(
        invites[0].conference_url.as_deref(),
        Some("https://meet.google.com/abc-defg-hij")
    );

    let only_unsafe = "\
BEGIN:VCALENDAR
BEGIN:VEVENT
UID:unsafe-2
DTSTART:20260520T100000Z
SUMMARY:No Safe Link
URL:javascript:alert(1)
LOCATION:data:text/plain;base64,SGVsbG8=
END:VEVENT
END:VCALENDAR";

    let invites2 = parse_calendar_invites(only_unsafe);
    assert_eq!(invites2.len(), 1);
    assert_eq!(invites2[0].conference_url, None);
}

#[test]
fn handles_malformed_truncated_and_empty_events_gracefully() {
    assert!(parse_calendar_invites("").is_empty());
    assert!(parse_calendar_invites("not a calendar at all").is_empty());

    let empty_event = "\
BEGIN:VCALENDAR
BEGIN:VEVENT
UID:empty-event
DESCRIPTION:No summary and no dtstart
END:VEVENT
END:VCALENDAR";
    assert!(parse_calendar_invites(empty_event).is_empty());

    let truncated = "\
BEGIN:VCALENDAR
BEGIN:VEVENT
UID:trunc-1
DTSTART:20260801T120000Z
SUMMARY:Truncated Event Without End";
    let parsed = parse_calendar_invites(truncated);
    assert_eq!(parsed.len(), 1);
    assert_eq!(parsed[0].uid, "trunc-1");
    assert_eq!(parsed[0].summary, "Truncated Event Without End");
}

#[test]
fn extracts_embedded_calendar_blocks_from_plain_text() {
    let email_body = "\
Hi team, forwarding the invite below:\n\
\n\
begin:vcalendar\n\
VERSION:2.0\n\
BEGIN:VEVENT\n\
UID:inline-1\n\
DTSTART:20260901T080000Z\n\
SUMMARY:Inline Forwarded Invite\n\
END:VEVENT\n\
End:VCalendar\n\
\n\
Thanks!";

    let blocks = extract_calendar_blocks_from_text(email_body);
    assert_eq!(blocks.len(), 1);
    assert!(blocks[0].starts_with("begin:vcalendar\r\n"));
    assert!(blocks[0].ends_with("End:VCalendar"));

    let invites = parse_calendar_invites(&blocks[0]);
    assert_eq!(invites.len(), 1);
    assert_eq!(invites[0].summary, "Inline Forwarded Invite");
}

#[test]
fn builds_rsvp_ics_with_crlf_and_injection_escaping() {
    let invite = CalendarInvite {
        uid: "uid-123\r\nINJECTED:bad".to_owned(),
        summary: "Design Review, Q2; Draft\nLine 2".to_owned(),
        description: None,
        location: None,
        conference_url: None,
        organizer_name: Some("Lin \"Zhiyao\"\r\nEvil".to_owned()),
        organizer_email: Some("mailto:lin@acme.dev\r\nBCC:x@y.z".to_owned()),
        attendees: vec![],
        start_raw: "20260515T140000".to_owned(),
        end_raw: Some("20260515T150000".to_owned()),
        start_ts: None,
        end_ts: None,
        timezone: Some("Asia/Shanghai".to_owned()),
        is_all_day: false,
        method: Some("REQUEST".to_owned()),
        status: Some("CONFIRMED".to_owned()),
        rrule: None,
        sequence: Some(1),
        raw_ics: String::new(),
    };

    let reply = build_rsvp_ics(
        &invite,
        "me@acme.dev\r\nX-EVIL:1",
        Some("Jiabin \"Feng\"\nTest"),
        CalendarRsvpStatus::Accepted,
        Some("Sounds good, see you there; thanks!\nBest"),
    );

    assert!(reply.ends_with("\r\n"));
    assert!(!reply.contains("\r\nINJECTED:bad"));
    assert!(!reply.contains("\r\nX-EVIL:1"));
    assert!(reply.contains("METHOD:REPLY\r\n"));
    assert!(reply.contains("UID:uid-123INJECTED:bad\r\n"));
    assert!(reply.contains("SUMMARY:Design Review\\, Q2\\; Draft\\nLine 2\r\n"));
    assert!(reply.contains("DTSTART;TZID=\"Asia/Shanghai\":20260515T140000\r\n"));
    assert!(reply.contains(
        "ATTENDEE;CN=\"Jiabin 'Feng'Test\";PARTSTAT=ACCEPTED:mailto:me@acme.devX-EVIL:1\r\n"
    ));
    assert!(reply.contains("COMMENT:Sounds good\\, see you there\\; thanks!\\nBest\r\n"));

    // Verify every line separator is strictly CRLF (no bare LF).
    let stripped = reply.replace("\r\n", "");
    assert!(!stripped.contains('\n'));
    assert!(!stripped.contains('\r'));
}

#[test]
fn rejects_credentialed_phishing_conference_urls() {
    assert_eq!(
        validate_http_url("https://zoom.us@evil-phish.example/j/123"),
        None
    );
    assert_eq!(validate_http_url("https://user:pass@zoom.us/j/123"), None);
    assert_eq!(validate_http_url("https://:pass@zoom.us/j/123"), None);

    let phish_ics = "\
BEGIN:VCALENDAR
BEGIN:VEVENT
UID:phish-1
DTSTART:20260520T100000Z
SUMMARY:Phishing Meeting
URL:https://zoom.us@evil-phish.example/j/123
X-ZOOM-URL:https://zoom.us@evil-phish.example/j/123
LOCATION:https://zoom.us@evil-phish.example/j/123
DESCRIPTION:Join https://zoom.us@evil-phish.example/j/123
END:VEVENT
END:VCALENDAR";

    let invites = parse_calendar_invites(phish_ics);
    assert_eq!(invites.len(), 1);
    assert_eq!(invites[0].conference_url, None);
}

#[test]
fn canonicalizes_windows_tzid_and_avoids_utc_fallback_for_unknown_or_floating() {
    let ics = "\
BEGIN:VCALENDAR
BEGIN:VEVENT
UID:win-tz-1
DTSTART;TZID=\"Pacific Standard Time\":20260515T090000
DTEND;TZID=\"Pacific Standard Time\":20260515T100000
SUMMARY:Pacific Sync
END:VEVENT
BEGIN:VEVENT
UID:unknown-tz-1
DTSTART;TZID=America/Toronto:20260515T090000
DTEND;TZID=America/Toronto:20260515T100000
SUMMARY:Toronto Sync
END:VEVENT
BEGIN:VEVENT
UID:floating-1
DTSTART:20260515T090000
DTEND:20260515T100000
SUMMARY:Floating Sync
END:VEVENT
BEGIN:VEVENT
UID:sydney-dst-1
DTSTART;TZID=\"AUS Eastern Standard Time\":20260115T090000
SUMMARY:Sydney Summer
END:VEVENT
BEGIN:VEVENT
UID:sydney-ambig-1
DTSTART;TZID=Australia/Sydney:20260405T023000
SUMMARY:Sydney DST Transition
END:VEVENT
END:VCALENDAR";

    let invites = parse_calendar_invites(ics);
    assert_eq!(invites.len(), 5);

    // Windows TZID canonicalized to IANA and offset computed (PDT = UTC-7 in May).
    assert_eq!(invites[0].timezone.as_deref(), Some("America/Los_Angeles"));
    let expected_pdt = days_from_civil(2026, 5, 15) * SECONDS_PER_DAY + 16 * 3600;
    assert_eq!(invites[0].start_ts, Some(expected_pdt));
    assert_eq!(invites[0].end_ts, Some(expected_pdt + 3600));

    // Unrecognized IANA TZID returns None for start_ts/end_ts while preserving raw & timezone.
    assert_eq!(invites[1].timezone.as_deref(), Some("America/Toronto"));
    assert_eq!(invites[1].start_raw, "20260515T090000");
    assert_eq!(invites[1].start_ts, None);
    assert_eq!(invites[1].end_ts, None);

    // Floating timestamp returns None for start_ts/end_ts while preserving start_raw.
    assert_eq!(invites[2].timezone, None);
    assert_eq!(invites[2].start_raw, "20260515T090000");
    assert_eq!(invites[2].start_ts, None);
    assert_eq!(invites[2].end_ts, None);

    // Australia/Sydney summer (Jan) uses AEDT (+11) and canonicalizes Windows TZID.
    assert_eq!(invites[3].timezone.as_deref(), Some("Australia/Sydney"));
    let expected_aedt = days_from_civil(2026, 1, 15) * SECONDS_PER_DAY - 2 * 3600;
    assert_eq!(invites[3].start_ts, Some(expected_aedt));

    // Australia/Sydney transition day (first Sunday in April 2026 = Apr 5) returns None.
    assert_eq!(invites[4].timezone.as_deref(), Some("Australia/Sydney"));
    assert_eq!(invites[4].start_ts, None);
}

#[test]
fn validates_organizer_email_and_prevents_tzid_parameter_injection() {
    let multi_org_ics = "\
BEGIN:VCALENDAR
BEGIN:VEVENT
UID:org-multi
DTSTART:20260520T100000Z
SUMMARY:Multi Organizer Injection
ORGANIZER:mailto:org@a.com, extra@b.com
END:VEVENT
END:VCALENDAR";

    let invites = parse_calendar_invites(multi_org_ics);
    assert_eq!(invites.len(), 1);
    assert_eq!(invites[0].organizer_email, None);

    // Injected TZID must be quoted and stripped of ", ;, :, CR, LF, NUL.
    let mut injected = invites[0].clone();
    injected.start_raw = "20260520T100000".to_owned();
    injected.timezone = Some("Asia/Shanghai\";VALUE=TEXT:evil\r\nX-BAD:1\0".to_owned());
    let reply = build_rsvp_ics(
        &injected,
        "me@acme.dev",
        None,
        CalendarRsvpStatus::Tentative,
        None,
    );
    assert!(
        reply.contains("DTSTART;TZID=\"Asia/ShanghaiVALUE=TEXTevilX-BAD1\":20260520T100000\r\n")
    );
    assert!(!reply.contains("\r\nX-BAD:1"));
}

#[test]
fn oversized_raw_ics_is_not_truncated_mid_vevent() {
    let padding = "A".repeat(MAX_RAW_ICS_BYTES + 1024);
    let huge_ics = format!(
        "BEGIN:VCALENDAR\r\nVERSION:2.0\r\nBEGIN:VEVENT\r\nUID:huge-1\r\nDTSTART:20260520T100000Z\r\nSUMMARY:Huge Event\r\nDESCRIPTION:{padding}\r\nEND:VEVENT\r\nEND:VCALENDAR\r\n"
    );
    let invites = parse_calendar_invites(&huge_ics);
    assert_eq!(invites.len(), 1);
    assert_eq!(invites[0].summary, "Huge Event");
    assert!(invites[0].raw_ics.is_empty());
}
