use std::path::Path;

pub fn demo_attachment_bytes(part_id: &str) -> (String, String, Vec<u8>) {
    match part_id {
        "0" => (
            "Plume-HIG-Checklist.txt".to_owned(),
            "text/plain".to_owned(),
            b"Plume macOS HIG Checklist:\n1. 3-column NavigationSplitView with native vibrancy\n2. Critically damped springs (dampingFraction: 1.0)\n3. Remote tracking pixels blocked by default\n4. One-click OTP copy from list, detail, and MenuBarExtra\n".to_vec(),
        ),
        "stripe-receipt-pdf" => (
            "Stripe-Receipt-2026-12.pdf".to_owned(),
            "application/pdf".to_owned(),
            build_minimal_pdf(
                "Stripe Receipt #2026-1208",
                &[
                    "Billed to: Jiabin (jiabin@gmail.com)",
                    "Date: December 2026",
                    "Plan: Plume Cloud Pro (Monthly)",
                    "Amount Paid: $49.00 USD",
                    "Payment Method: Visa **** 4242",
                    "Status: Paid in full",
                ],
            ),
        ),
        "cloudops-invoice-pdf" => (
            "CloudOps-Q1-Invoice-2026.pdf".to_owned(),
            "application/pdf".to_owned(),
            build_minimal_pdf(
                "CloudOps Q1 Infrastructure Invoice",
                &[
                    "Customer: Plume Studio (jiabin@studio.example.com)",
                    "Invoice No: CO-2026-Q1-0092",
                    "Cluster: Dedicated ARM64 Production Nodes (4x)",
                    "Billing Period: Jan 1, 2026 - Mar 31, 2026",
                    "Total Due: $1,280.00 USD",
                ],
            ),
        ),
        "icon-png" => (
            "Plume-Icon-Preview.png".to_owned(),
            "image/png".to_owned(),
            build_minimal_png(64, 64),
        ),
        "release-zip" => (
            "Q4-Release-Assets.zip".to_owned(),
            "application/zip".to_owned(),
            build_minimal_zip(
                "README.txt",
                b"Plume Mail Q4 Release Assets\n\nIncludes signed macOS build metadata, HIG icon exports, and changelog notes.\n",
            ),
        ),
        "invite-ics" => (
            "invite.ics".to_owned(),
            "text/calendar; method=REQUEST; charset=UTF-8".to_owned(),
            build_demo_invite_ics(),
        ),
        _ => (
            "Shortcuts-Reference.md".to_owned(),
            "text/markdown".to_owned(),
            b"# Plume Keyboard Shortcuts\n\n- `Cmd+N`: Compose\n- `Cmd+K`: Command Palette\n- `J / K`: Next / Previous Message\n- `E`: Archive\n- `S`: Snooze\n- `U`: Toggle Read\n- `/`: Focus Search\n".to_vec(),
        ),
    }
}

fn escape_pdf_string(input: &str) -> String {
    let mut out = String::with_capacity(input.len());
    for ch in input.chars() {
        match ch {
            '\\' => out.push_str("\\\\"),
            '(' => out.push_str("\\("),
            ')' => out.push_str("\\)"),
            c if c.is_ascii() => out.push(c),
            _ => out.push('?'),
        }
    }
    out
}

fn build_minimal_pdf(title: &str, lines: &[&str]) -> Vec<u8> {
    let mut stream = format!(
        "BT\n/F1 18 Tf\n56 720 Td\n({}) Tj\n/F1 12 Tf\n0 -28 Td\n",
        escape_pdf_string(title)
    );
    for (idx, line) in lines.iter().enumerate() {
        if idx > 0 {
            stream.push_str("0 -18 Td\n");
        }
        stream.push_str(&format!("({}) Tj\n", escape_pdf_string(line)));
    }
    stream.push_str("ET\n");

    let objects = [
        "1 0 obj\n<< /Type /Catalog /Pages 2 0 R >>\nendobj\n".to_owned(),
        "2 0 obj\n<< /Type /Pages /Kids [3 0 R] /Count 1 >>\nendobj\n".to_owned(),
        "3 0 obj\n<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Resources << /Font << /F1 4 0 R >> >> /Contents 5 0 R >>\nendobj\n".to_owned(),
        "4 0 obj\n<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>\nendobj\n".to_owned(),
        format!(
            "5 0 obj\n<< /Length {} >>\nstream\n{}endstream\nendobj\n",
            stream.len(),
            stream
        ),
    ];

    let mut pdf = Vec::new();
    pdf.extend_from_slice(b"%PDF-1.4\n");

    let mut offsets = Vec::with_capacity(objects.len());
    for obj in &objects {
        offsets.push(pdf.len());
        pdf.extend_from_slice(obj.as_bytes());
    }

    let xref_offset = pdf.len();
    pdf.extend_from_slice(format!("xref\n0 {}\n", objects.len() + 1).as_bytes());
    pdf.extend_from_slice(b"0000000000 65535 f \n");
    for off in offsets {
        pdf.extend_from_slice(format!("{off:010} 00000 n \n").as_bytes());
    }
    pdf.extend_from_slice(
        format!(
            "trailer\n<< /Size {} /Root 1 0 R >>\nstartxref\n{}\n%%EOF\n",
            objects.len() + 1,
            xref_offset
        )
        .as_bytes(),
    );
    pdf
}

fn crc32_ieee(data: &[u8]) -> u32 {
    let mut crc: u32 = 0xFFFF_FFFF;
    for &byte in data {
        crc ^= u32::from(byte);
        for _ in 0..8 {
            if crc & 1 != 0 {
                crc = (crc >> 1) ^ 0xEDB8_8320;
            } else {
                crc >>= 1;
            }
        }
    }
    !crc
}

fn adler32(data: &[u8]) -> u32 {
    const MOD_ADLER: u32 = 65521;
    let mut a: u32 = 1;
    let mut b: u32 = 0;
    for &byte in data {
        a = (a + u32::from(byte)) % MOD_ADLER;
        b = (b + a) % MOD_ADLER;
    }
    (b << 16) | a
}

fn push_png_chunk(out: &mut Vec<u8>, chunk_type: &[u8; 4], payload: &[u8]) {
    out.extend_from_slice(&(payload.len() as u32).to_be_bytes());
    let crc_start = out.len();
    out.extend_from_slice(chunk_type);
    out.extend_from_slice(payload);
    let crc = crc32_ieee(&out[crc_start..]);
    out.extend_from_slice(&crc.to_be_bytes());
}

fn zlib_store(raw: &[u8]) -> Vec<u8> {
    let mut out = Vec::with_capacity(raw.len() + 16);
    out.push(0x78);
    out.push(0x01);

    let mut pos = 0;
    while pos < raw.len() {
        let chunk_len = (raw.len() - pos).min(65535);
        let is_final = pos + chunk_len == raw.len();
        out.push(if is_final { 0x01 } else { 0x00 });
        let len_u16 = chunk_len as u16;
        out.extend_from_slice(&len_u16.to_le_bytes());
        out.extend_from_slice(&(!len_u16).to_le_bytes());
        out.extend_from_slice(&raw[pos..pos + chunk_len]);
        pos += chunk_len;
    }
    if raw.is_empty() {
        out.extend_from_slice(&[0x01, 0x00, 0x00, 0xFF, 0xFF]);
    }
    out.extend_from_slice(&adler32(raw).to_be_bytes());
    out
}

fn build_minimal_png(width: u32, height: u32) -> Vec<u8> {
    let mut raw = Vec::with_capacity((height * (1 + width * 4)) as usize);
    for y in 0..height {
        raw.push(0x00); // Filter type 0 (None)
        for x in 0..width {
            let r = (36 + (x * 48 / width.max(1))) as u8;
            let g = (94 + (y * 62 / height.max(1))) as u8;
            let b = 228u8;
            let a = 255u8;
            raw.extend_from_slice(&[r, g, b, a]);
        }
    }

    let mut ihdr = Vec::with_capacity(13);
    ihdr.extend_from_slice(&width.to_be_bytes());
    ihdr.extend_from_slice(&height.to_be_bytes());
    ihdr.push(8); // bit depth
    ihdr.push(6); // RGBA
    ihdr.push(0); // compression
    ihdr.push(0); // filter
    ihdr.push(0); // interlace

    let idat = zlib_store(&raw);

    let mut png = Vec::with_capacity(64 + idat.len());
    png.extend_from_slice(b"\x89PNG\r\n\x1a\n");
    push_png_chunk(&mut png, b"IHDR", &ihdr);
    push_png_chunk(&mut png, b"IDAT", &idat);
    push_png_chunk(&mut png, b"IEND", &[]);
    png
}

fn build_minimal_zip(filename: &str, content: &[u8]) -> Vec<u8> {
    let name_bytes = filename.as_bytes();
    let crc = crc32_ieee(content);
    let size = content.len() as u32;
    let name_len = name_bytes.len() as u16;

    let mut zip = Vec::new();
    let local_header_offset = zip.len() as u32;

    // Local file header
    zip.extend_from_slice(b"PK\x03\x04");
    zip.extend_from_slice(&20u16.to_le_bytes()); // version needed
    zip.extend_from_slice(&0u16.to_le_bytes()); // flags
    zip.extend_from_slice(&0u16.to_le_bytes()); // compression: stored
    zip.extend_from_slice(&0u16.to_le_bytes()); // mod time
    zip.extend_from_slice(&0u16.to_le_bytes()); // mod date
    zip.extend_from_slice(&crc.to_le_bytes());
    zip.extend_from_slice(&size.to_le_bytes());
    zip.extend_from_slice(&size.to_le_bytes());
    zip.extend_from_slice(&name_len.to_le_bytes());
    zip.extend_from_slice(&0u16.to_le_bytes()); // extra len
    zip.extend_from_slice(name_bytes);
    zip.extend_from_slice(content);

    // Central directory header
    let cd_offset = zip.len() as u32;
    zip.extend_from_slice(b"PK\x01\x02");
    zip.extend_from_slice(&20u16.to_le_bytes()); // version made by
    zip.extend_from_slice(&20u16.to_le_bytes()); // version needed
    zip.extend_from_slice(&0u16.to_le_bytes()); // flags
    zip.extend_from_slice(&0u16.to_le_bytes()); // compression: stored
    zip.extend_from_slice(&0u16.to_le_bytes()); // mod time
    zip.extend_from_slice(&0u16.to_le_bytes()); // mod date
    zip.extend_from_slice(&crc.to_le_bytes());
    zip.extend_from_slice(&size.to_le_bytes());
    zip.extend_from_slice(&size.to_le_bytes());
    zip.extend_from_slice(&name_len.to_le_bytes());
    zip.extend_from_slice(&0u16.to_le_bytes()); // extra len
    zip.extend_from_slice(&0u16.to_le_bytes()); // comment len
    zip.extend_from_slice(&0u16.to_le_bytes()); // disk number
    zip.extend_from_slice(&0u16.to_le_bytes()); // internal attrs
    zip.extend_from_slice(&0u32.to_le_bytes()); // external attrs
    zip.extend_from_slice(&local_header_offset.to_le_bytes());
    zip.extend_from_slice(name_bytes);
    let cd_size = (zip.len() as u32) - cd_offset;

    // End of central directory record
    zip.extend_from_slice(b"PK\x05\x06");
    zip.extend_from_slice(&0u16.to_le_bytes()); // disk number
    zip.extend_from_slice(&0u16.to_le_bytes()); // start disk
    zip.extend_from_slice(&1u16.to_le_bytes()); // entries on disk
    zip.extend_from_slice(&1u16.to_le_bytes()); // total entries
    zip.extend_from_slice(&cd_size.to_le_bytes());
    zip.extend_from_slice(&cd_offset.to_le_bytes());
    zip.extend_from_slice(&0u16.to_le_bytes()); // comment len

    zip
}

fn build_demo_invite_ics() -> Vec<u8> {
    let now_utc = time::OffsetDateTime::now_utc();
    let shanghai_offset = time::UtcOffset::from_hms(8, 0, 0).unwrap_or(time::UtcOffset::UTC);
    let tomorrow = (now_utc.to_offset(shanghai_offset) + time::Duration::days(1)).date();
    let y = tomorrow.year();
    let m = u8::from(tomorrow.month());
    let d = tomorrow.day();
    let dtstart = format!("{y:04}{m:02}{d:02}T140000");
    let dtend = format!("{y:04}{m:02}{d:02}T150000");

    let stamp_date = now_utc.date();
    let dtstamp = format!(
        "{:04}{:02}{:02}T{:02}{:02}{:02}Z",
        stamp_date.year(),
        u8::from(stamp_date.month()),
        stamp_date.day(),
        now_utc.hour(),
        now_utc.minute(),
        now_utc.second()
    );

    let ics = [
        "BEGIN:VCALENDAR".to_owned(),
        "VERSION:2.0".to_owned(),
        "PRODID:-//Plume Studio//Calendar//EN".to_owned(),
        "METHOD:REQUEST".to_owned(),
        "X-WR-TIMEZONE:Asia/Shanghai".to_owned(),
        "BEGIN:VEVENT".to_owned(),
        "UID:demo-q1-arch-review-2026@studio.example.com".to_owned(),
        format!("DTSTAMP:{dtstamp}"),
        format!("DTSTART;TZID=Asia/Shanghai:{dtstart}"),
        format!("DTEND;TZID=Asia/Shanghai:{dtend}"),
        "SUMMARY:Q1 产品架构评审会 / Q1 Architecture Review".to_owned(),
        "DESCRIPTION:议程：\\n1. Rust 异步同步内核与本地 SQLite WAL 架构回顾\\n2. 自定义彩色标签与日历邀请解析方案确认\\n3. macOS 原生界面性能与发版节奏\\n\\nZoom: https://zoom.us/j/98765432100".to_owned(),
        "LOCATION:上海研发中心 5F 望江厅 / Zoom".to_owned(),
        "URL:https://zoom.us/j/98765432100".to_owned(),
        "ORGANIZER;CN=Lin Zhiyao:mailto:zhiyao.lin@studio.example.com".to_owned(),
        "ATTENDEE;CN=\"Jiabin Feng\";ROLE=REQ-PARTICIPANT;PARTSTAT=NEEDS-ACTION:mailto:jiabin@studio.example.com".to_owned(),
        "ATTENDEE;CN=\"Alex Chen\";ROLE=REQ-PARTICIPANT;PARTSTAT=ACCEPTED:mailto:alex.chen@gmail.com".to_owned(),
        "ATTENDEE;CN=\"David Wu\";ROLE=OPT-PARTICIPANT;PARTSTAT=TENTATIVE:mailto:david@partner.dev".to_owned(),
        "RRULE:FREQ=WEEKLY;BYDAY=TH".to_owned(),
        "STATUS:CONFIRMED".to_owned(),
        "SEQUENCE:1".to_owned(),
        "END:VEVENT".to_owned(),
        "END:VCALENDAR".to_owned(),
    ]
    .join("\r\n")
        + "\r\n";

    ics.into_bytes()
}

pub fn seed_demo_attachment_cache(attachment_cache_dir: &Path) {
    let now_ts = time::OffsetDateTime::now_utc().unix_timestamp();
    let samples: [(&str, &str, usize, i64); 4] = [
        ("work", "q4-architecture-deck.pdf.cache", 520 * 1024, 48),
        ("work", "sprint-metrics-export.xlsx.cache", 280 * 1024, 3),
        ("gmail", "tokyo-itinerary-receipt.pdf.cache", 340 * 1024, 62),
        ("icloud", "studio-brand-assets.zip.cache", 190 * 1024, 5),
    ];

    for (acct, name, size, age_days) in samples {
        let dir = attachment_cache_dir.join(acct);
        if std::fs::create_dir_all(&dir).is_err() {
            continue;
        }
        let path = dir.join(name);
        if path.exists() {
            continue;
        }
        let payload = vec![0x50u8; size];
        if std::fs::write(&path, payload).is_ok() {
            let mtime = std::time::UNIX_EPOCH
                + std::time::Duration::from_secs(
                    now_ts.saturating_sub(age_days * 86_400).max(0) as u64
                );
            if let Ok(file) = std::fs::OpenOptions::new().write(true).open(&path) {
                let _ = file.set_modified(mtime);
            }
        }
    }
}
