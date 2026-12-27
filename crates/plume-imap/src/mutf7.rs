/// RFC 3501 §5.1.3 Modified UTF-7 codec for IMAP mailbox names (e.g. Chinese folder names).
use base64::{Engine as _, engine::general_purpose::STANDARD_NO_PAD};

pub fn decode_mutf7(input: &str) -> String {
    let mut out = String::with_capacity(input.len());
    let bytes = input.as_bytes();
    let mut i = 0;
    while i < bytes.len() {
        if bytes[i] == b'&' {
            i += 1;
            if i < bytes.len() && bytes[i] == b'-' {
                out.push('&');
                i += 1;
                continue;
            }
            let start = i;
            while i < bytes.len() && bytes[i] != b'-' {
                i += 1;
            }
            let encoded = &input[start..i];
            if i < bytes.len() && bytes[i] == b'-' {
                i += 1;
            }
            let std_b64 = encoded.replace(',', "/");
            if let Ok(raw) = STANDARD_NO_PAD.decode(std_b64) {
                let u16s: Vec<u16> = raw
                    .as_chunks::<2>()
                    .0
                    .iter()
                    .map(|c| u16::from_be_bytes([c[0], c[1]]))
                    .collect();
                if let Ok(decoded) = String::from_utf16(&u16s) {
                    out.push_str(&decoded);
                }
            }
        } else {
            out.push(bytes[i] as char);
            i += 1;
        }
    }
    out
}

pub fn encode_mutf7(input: &str) -> String {
    let mut out = String::with_capacity(input.len());
    let mut non_ascii: Vec<u16> = Vec::new();
    let flush = |buf: &mut Vec<u16>, out: &mut String| {
        if buf.is_empty() {
            return;
        }
        let mut bytes = Vec::with_capacity(buf.len() * 2);
        for &u in buf.iter() {
            bytes.extend_from_slice(&u.to_be_bytes());
        }
        let b64 = STANDARD_NO_PAD.encode(bytes).replace('/', ",");
        out.push('&');
        out.push_str(&b64);
        out.push('-');
        buf.clear();
    };

    for ch in input.chars() {
        if ch == '&' {
            flush(&mut non_ascii, &mut out);
            out.push_str("&-");
        } else if (0x20..=0x7e).contains(&(ch as u32)) {
            flush(&mut non_ascii, &mut out);
            out.push(ch);
        } else {
            let mut tmp = [0u16; 2];
            non_ascii.extend_from_slice(ch.encode_utf16(&mut tmp));
        }
    }
    flush(&mut non_ascii, &mut out);
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn roundtrip_chinese_and_ampersand_folder_names() {
        let names = [
            "INBOX",
            "已发送",
            "草稿箱",
            "垃圾邮件",
            "Work & Life",
            "[Gmail]/所有邮件",
        ];
        for name in names {
            let enc = encode_mutf7(name);
            let dec = decode_mutf7(&enc);
            assert_eq!(dec, name, "failed roundtrip for {name} (enc={enc})");
        }
    }
}
