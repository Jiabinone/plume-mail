use plume_core::{AiSummaryResult, AiTodoItem, MailCategory, Result};
use serde::Deserialize;

use crate::parsers::{
    parse_ai_otp_output, parse_polished_email_output, parse_streaming_summary, reply_subject_for,
    strip_code_fences,
};
use crate::translation::{build_glossary_prompt_section, describe_translation_tone};
use crate::{
    AiClassification, AiClient, AiOtpResult, AiSubscriptionDigestOutput,
    AiSubscriptionDigestOutputItem, SubscriptionDigestInput, TranslationGlossaryItem,
};

impl AiClient {
    pub async fn summarize(
        &self,
        subject: &str,
        body: &str,
        output_language: Option<&str>,
    ) -> Result<AiSummaryResult> {
        let prompt = format!(
            "Subject: {subject}\n\nBody:\n{}",
            body.chars().take(6000).collect::<String>()
        );
        let lang_instruction = match output_language.map(str::trim).filter(|s| !s.is_empty()) {
            Some(code) => format!(
                "Write the entire response (tldr and all bullet_points) strictly in {}.",
                describe_language(code)
            ),
            None => "Respond in the email's language.".to_owned(),
        };
        let system = format!(
            "You are a concise email assistant. Return JSON strictly matching {{\"tldr\": \"...\", \"bullet_points\": [\"...\"]}}. {lang_instruction}"
        );
        let raw = self.complete(&system, &prompt).await?;
        let cleaned = strip_code_fences(&raw);
        if let Ok(parsed) = serde_json::from_str::<AiSummaryResult>(cleaned) {
            return Ok(parsed);
        }
        Ok(AiSummaryResult {
            tldr: raw,
            bullet_points: Vec::new(),
        })
    }

    pub async fn summarize_stream<F>(
        &self,
        subject: &str,
        body: &str,
        output_language: Option<&str>,
        on_delta: F,
    ) -> Result<AiSummaryResult>
    where
        F: FnMut(String) + Send,
    {
        let prompt = format!(
            "Subject: {subject}\n\nBody:\n{}",
            body.chars().take(6000).collect::<String>()
        );
        let lang_instruction = match output_language.map(str::trim).filter(|s| !s.is_empty()) {
            Some(code) => format!(
                "Write the entire summary strictly in {}.",
                describe_language(code)
            ),
            None => "Respond in the email's language.".to_owned(),
        };
        let system = format!(
            "You are a concise email assistant. Output clean plain text ONLY (strictly NO JSON, NO braces, NO markdown code fences). Line 1: a single concise TL;DR sentence. Subsequent lines: 2 to 4 concise key takeaways, each starting with '- '. {lang_instruction}"
        );
        let raw = self.complete_stream(&system, &prompt, on_delta).await?;
        Ok(parse_streaming_summary(&raw))
    }

    pub async fn translate(
        &self,
        subject: &str,
        body: &str,
        target_language: &str,
    ) -> Result<(String, String)> {
        self.translate_with_options(subject, body, target_language, None, &[])
            .await
    }

    /// Translates an email subject and body (or `[SEG N]` segmented payload) into `target_language`
    /// while optionally enforcing a translation `tone` and structured `glossary` rules.
    pub async fn translate_with_options(
        &self,
        subject: &str,
        body: &str,
        target_language: &str,
        tone: Option<&str>,
        glossary: &[TranslationGlossaryItem],
    ) -> Result<(String, String)> {
        let lang_desc = describe_language(target_language);
        let has_seg_markers = body.contains("[SEG 0]") || body.contains("[SEG ");
        let mut system_prompt = if has_seg_markers {
            format!(
                "Translate the email subject and each [SEG N] text segment accurately into {lang_desc}. Preserve every `[SEG N]` marker verbatim at the start of its own line, keep the exact same index numbers, and do not merge, drop, or reorder segments. Return JSON strictly matching {{\"translated_subject\": \"...\", \"translated_body\": \"...\"}}."
            )
        } else {
            format!(
                "Translate the email subject and body accurately into {lang_desc}. Return JSON strictly matching {{\"translated_subject\": \"...\", \"translated_body\": \"...\"}}."
            )
        };
        if let Some(tone_val) = tone.and_then(non_empty) {
            system_prompt.push_str("\nStyle & Tone: ");
            system_prompt.push_str(describe_translation_tone(tone_val));
        }
        let glossary_section = build_glossary_prompt_section(glossary);
        if !glossary_section.is_empty() {
            system_prompt.push_str("\n\n");
            system_prompt.push_str(&glossary_section);
        }

        let prompt = format!(
            "Target language: {lang_desc}\nSubject: {subject}\n\nBody:\n{}",
            body.chars().take(12000).collect::<String>()
        );
        let raw = self.complete(&system_prompt, &prompt).await?;
        let cleaned = strip_code_fences(&raw);
        #[derive(Deserialize)]
        struct TransOut {
            translated_subject: String,
            translated_body: String,
        }
        if let Ok(parsed) = serde_json::from_str::<TransOut>(cleaned) {
            return Ok((parsed.translated_subject, parsed.translated_body));
        }
        Ok((subject.to_owned(), raw))
    }

    /// Executes a non-translation completion or structured-JSON instruction prompt.
    pub async fn complete_text(
        &self,
        system: Option<&str>,
        prompt: &str,
        output_language: Option<&str>,
        response_format: Option<&str>,
        glossary: &[TranslationGlossaryItem],
    ) -> Result<String> {
        let wants_json = response_format
            .and_then(non_empty)
            .is_some_and(|fmt| fmt.eq_ignore_ascii_case("json"));
        let mut system_prompt = match system.and_then(non_empty) {
            Some(custom) => custom.to_owned(),
            None => "You are a precise, helpful AI assistant for Plume Mail. Follow the user's instructions accurately.".to_owned(),
        };
        if wants_json {
            system_prompt.push_str(
                "\nReturn ONLY valid JSON matching the exact schema requested in the user prompt. Do not translate the instructions, do not wrap in markdown fences, and do not add commentary outside the JSON.",
            );
        }
        if let Some(lang) = output_language.and_then(non_empty) {
            system_prompt.push_str(&format!(
                "\nWrite human-readable prose fields in {} unless the prompt explicitly requests bilingual fields or another language.",
                describe_language(lang)
            ));
        }
        let glossary_section = build_glossary_prompt_section(glossary);
        if !glossary_section.is_empty() {
            system_prompt.push_str("\n\n");
            system_prompt.push_str(&glossary_section);
        }

        let truncated_prompt: String = prompt.chars().take(16_000).collect();
        let raw = self.complete(&system_prompt, &truncated_prompt).await?;
        if wants_json {
            Ok(strip_code_fences(&raw).trim().to_owned())
        } else {
            Ok(raw.trim().to_owned())
        }
    }

    pub async fn extract_todos(
        &self,
        subject: &str,
        body: &str,
        output_language: Option<&str>,
    ) -> Result<Vec<AiTodoItem>> {
        let prompt = format!(
            "Subject: {subject}\n\nBody:\n{}",
            body.chars().take(6000).collect::<String>()
        );
        let lang_instruction = match output_language.map(str::trim).filter(|s| !s.is_empty()) {
            Some(code) => format!(
                "Write all task descriptions and due_hint values strictly in {}.",
                describe_language(code)
            ),
            None => "Respond in the email's language.".to_owned(),
        };
        let system = format!(
            "Extract actionable to-do items from this email. Return a JSON array of objects: [{{\"task\": \"...\", \"due_hint\": null or \"...\"}}]. Return [] if no action is required. {lang_instruction}"
        );
        let raw = self.complete(&system, &prompt).await?;
        let cleaned = strip_code_fences(&raw);
        Ok(serde_json::from_str::<Vec<AiTodoItem>>(cleaned).unwrap_or_default())
    }

    pub async fn draft_reply(
        &self,
        subject: &str,
        from: &str,
        body: &str,
        instruction: Option<&str>,
        output_language: Option<&str>,
    ) -> Result<(String, String)> {
        let instr = instruction.unwrap_or("Write a polite, concise reply.");
        let prompt = format!(
            "From: {from}\nSubject: {subject}\nInstruction: {instr}\n\nOriginal Email:\n{}",
            body.chars().take(5000).collect::<String>()
        );
        let lang_instruction = match output_language.map(str::trim).filter(|s| !s.is_empty()) {
            Some(code) => format!(
                " Write the reply body strictly in {} unless the instruction requests another language.",
                describe_language(code)
            ),
            None => String::new(),
        };
        let system = format!(
            "Draft a natural, concise email reply body only (no subject line, no markdown fences).{lang_instruction}"
        );
        let reply_body = self.complete(&system, &prompt).await?;
        let reply_subject = reply_subject_for(subject);
        Ok((reply_subject, reply_body))
    }

    pub async fn draft_reply_stream<F>(
        &self,
        subject: &str,
        from: &str,
        body: &str,
        instruction: Option<&str>,
        output_language: Option<&str>,
        on_delta: F,
    ) -> Result<(String, String)>
    where
        F: FnMut(String) + Send,
    {
        let instr = instruction.unwrap_or("Write a polite, concise reply.");
        let prompt = format!(
            "From: {from}\nSubject: {subject}\nInstruction: {instr}\n\nOriginal Email:\n{}",
            body.chars().take(5000).collect::<String>()
        );
        let lang_instruction = match output_language.map(str::trim).filter(|s| !s.is_empty()) {
            Some(code) => format!(
                " Write the reply body strictly in {} unless the instruction requests another language.",
                describe_language(code)
            ),
            None => String::new(),
        };
        let system = format!(
            "Draft a natural, concise email reply body only (no subject line, no markdown fences).{lang_instruction}"
        );
        let reply_body = self.complete_stream(&system, &prompt, on_delta).await?;
        let reply_subject = reply_subject_for(subject);
        Ok((reply_subject, reply_body))
    }

    /// Streams a polished version of a compose draft using a preset style while preserving
    /// factual details (dates, numbers, URLs, addresses, signatures, and original language).
    pub async fn polish_text_stream<F>(
        &self,
        subject: &str,
        body: &str,
        style: &str,
        include_subject: bool,
        on_delta: F,
    ) -> Result<(String, String)>
    where
        F: FnMut(String) + Send,
    {
        let should_polish_subject = include_subject && !subject.trim().is_empty();
        let style_directive = match style.trim().to_ascii_lowercase().as_str() {
            "professional" => {
                "Rewrite in a polished, confident, professional business tone suitable for clients or executives."
            }
            "concise" => {
                "Tighten and condense the message so it is crisp, direct, and easy to scan while preserving every key fact and action item."
            }
            "polite" => {
                "Soften the phrasing to sound warm, respectful, and diplomatic while keeping the core request clear."
            }
            _ => {
                "Improve clarity, flow, and grammar while keeping the author's original meaning and natural voice."
            }
        };
        let format_rule = if should_polish_subject {
            "Output format MUST be:\nSUBJECT: <single-line polished subject>\n---\n<polished body>\nDo not wrap in markdown fences or add any commentary."
        } else {
            "Return ONLY the polished email body text. Do not include a subject line, markdown code fences, or any commentary."
        };
        let system = format!(
            "You are an expert email editor. {style_directive} \
             Keep the exact same language as the input draft. \
             STRICTLY preserve all factual details including dates, times, numbers, prices, URLs, email addresses, people/company names, signatures, and quoted reply blocks. \
             {format_rule}"
        );
        let trimmed_body: String = body.chars().take(6000).collect();
        let prompt = if should_polish_subject {
            format!("Subject: {}\n\nBody:\n{}", subject.trim(), trimmed_body)
        } else {
            trimmed_body
        };
        let raw = self.complete_stream(&system, &prompt, on_delta).await?;
        Ok(parse_polished_email_output(
            &raw,
            subject,
            should_polish_subject,
        ))
    }

    pub async fn classify_message(
        &self,
        subject: &str,
        from: &str,
        body: &str,
        output_language: Option<&str>,
    ) -> Result<AiClassification> {
        let prompt = format!(
            "From: {from}\nSubject: {subject}\n\nBody:\n{}",
            body.chars().take(4000).collect::<String>()
        );
        let lang_instruction = match output_language.map(str::trim).filter(|s| !s.is_empty()) {
            Some(code) => format!(
                "Write the `reason` strictly in {} as one concise sentence (under 20 words).",
                describe_language(code)
            ),
            None => "Write the `reason` in the email's language as one concise sentence (under 20 words).".to_owned(),
        };
        let system = format!(
            "You are an email triage classifier. Classify the email into exactly one category:\n\
             - primary: direct human conversations, personal/work discussions, or urgent security/OTP/login verification notices (NEVER classify OTP or security codes as promotions).\n\
             - promotions: marketing ads, discounts, coupons, product sales blasts, or unsolicited commercial cold outreach.\n\
             - newsletters: subscribed digests, weekly issues, editorial roundups, or mailing lists.\n\
             - updates: automated transactional receipts, invoices, order/shipping notices, billing statements, or CI/system alerts.\n\
             Return JSON strictly matching {{\"category\": \"primary|promotions|newsletters|updates\", \"reason\": \"...\"}} with no extra text. {lang_instruction}"
        );
        let raw = self.complete(&system, &prompt).await?;
        let cleaned = strip_code_fences(&raw).trim();
        #[derive(Deserialize)]
        struct ClassifyOut {
            #[serde(default)]
            category: String,
            #[serde(default)]
            reason: String,
        }
        if let Ok(parsed) = serde_json::from_str::<ClassifyOut>(cleaned) {
            let category =
                MailCategory::parse_loose(&parsed.category).unwrap_or(MailCategory::Primary);
            let reason = parsed.reason.trim().to_owned();
            return Ok(AiClassification { category, reason });
        }
        Ok(AiClassification {
            category: MailCategory::Primary,
            reason: cleaned.lines().next().unwrap_or("").trim().to_owned(),
        })
    }

    pub async fn extract_otp(&self, from: &str, subject: &str, body: &str) -> Result<AiOtpResult> {
        let prompt = format!(
            "From: {from}\nSubject: {subject}\n\nBody:\n{}",
            body.chars().take(2000).collect::<String>()
        );
        let system = "You are a strict one-time verification code (OTP) extractor for emails.\n\
             Determine whether this email is delivering a one-time login, security, 2FA, or account verification code.\n\
             Rules:\n\
             - Return is_otp=true ONLY if there is a genuine verification/security/login code meant for the user to enter.\n\
             - NEVER return order numbers, invoice numbers, tracking numbers, phone numbers, postal/ZIP codes, card last-4 digits, years, prices, or URL IDs.\n\
             - Copy the code verbatim as it appears in the email.\n\
             - Return JSON strictly matching {\"is_otp\": true|false, \"code\": \"...\"|null, \"service\": \"...\"|null} with no extra text.";
        let raw = self.complete(system, &prompt).await?;
        Ok(parse_ai_otp_output(&raw))
    }

    pub async fn digest_subscriptions(
        &self,
        items: &[SubscriptionDigestInput<'_>],
        output_language: Option<&str>,
    ) -> Result<AiSubscriptionDigestOutput> {
        if items.is_empty() {
            return Ok(AiSubscriptionDigestOutput {
                headline: String::new(),
                items: Vec::new(),
            });
        }

        let mut prompt = String::from("Unread newsletters & subscriptions:\n\n");
        for (idx, item) in items.iter().enumerate() {
            let snippet_trimmed: String = item.snippet.trim().chars().take(320).collect();
            prompt.push_str(&format!(
                "{}. message_id: {}\n   sender_name: {}\n   subject: {}\n   snippet: {}\n\n",
                idx + 1,
                item.message_id,
                item.sender_name,
                item.subject,
                snippet_trimmed
            ));
        }

        let lang_instruction = match output_language.map(str::trim).filter(|s| !s.is_empty()) {
            Some(code) => format!(
                "Write `headline` and every item's `takeaway` strictly in {}.",
                describe_language(code)
            ),
            None => {
                "Write `headline` and each `takeaway` in the primary language of the newsletters."
                    .to_owned()
            }
        };
        let system = format!(
            "You are an editorial newsletter digest assistant. Condense the unread subscriptions into one crisp headline and one concise takeaway (1 sentence, under 30 words) per item. \
             Preserve each item's exact `message_id`, `sender_name`, and `subject`. \
             Return JSON strictly matching {{\"headline\": \"...\", \"items\": [{{\"message_id\": \"...\", \"sender_name\": \"...\", \"subject\": \"...\", \"takeaway\": \"...\"}}]}} with no extra commentary. {lang_instruction}"
        );

        let raw = self.complete(&system, &prompt).await?;
        let cleaned = strip_code_fences(&raw).trim();
        if let Ok(mut parsed) = serde_json::from_str::<AiSubscriptionDigestOutput>(cleaned) {
            parsed.headline = parsed.headline.trim().to_owned();
            for out_item in &mut parsed.items {
                out_item.message_id = out_item.message_id.trim().to_owned();
                out_item.sender_name = out_item.sender_name.trim().to_owned();
                out_item.subject = out_item.subject.trim().to_owned();
                out_item.takeaway = out_item.takeaway.trim().to_owned();
                if let Some(src) = items.iter().find(|i| i.message_id == out_item.message_id) {
                    if out_item.sender_name.is_empty() {
                        out_item.sender_name = src.sender_name.to_owned();
                    }
                    if out_item.subject.is_empty() {
                        out_item.subject = src.subject.to_owned();
                    }
                    if out_item.takeaway.is_empty() {
                        out_item.takeaway = src.snippet.trim().to_owned();
                    }
                }
            }
            if !parsed.headline.is_empty() || !parsed.items.is_empty() {
                return Ok(parsed);
            }
        }

        let fallback_headline = cleaned
            .lines()
            .map(str::trim)
            .find(|l| !l.is_empty())
            .unwrap_or("Subscription Digest")
            .to_owned();
        let fallback_items = items
            .iter()
            .map(|src| AiSubscriptionDigestOutputItem {
                message_id: src.message_id.to_owned(),
                sender_name: src.sender_name.to_owned(),
                subject: src.subject.to_owned(),
                takeaway: src.snippet.trim().to_owned(),
            })
            .collect();
        Ok(AiSubscriptionDigestOutput {
            headline: fallback_headline,
            items: fallback_items,
        })
    }
}

pub(crate) fn describe_language(code: &str) -> String {
    let norm = code.trim().replace('_', "-").to_ascii_lowercase();
    if norm == "zh" || norm.starts_with("zh-cn") || norm.starts_with("zh-hans") {
        "Simplified Chinese (zh-CN)".to_owned()
    } else if norm == "en" || norm.starts_with("en-") {
        "English".to_owned()
    } else if norm == "ja" || norm.starts_with("ja-") {
        "Japanese".to_owned()
    } else if norm == "ko" || norm.starts_with("ko-") {
        "Korean".to_owned()
    } else if norm == "fr" || norm.starts_with("fr-") {
        "French".to_owned()
    } else if norm == "de" || norm.starts_with("de-") {
        "German".to_owned()
    } else if norm == "es" || norm.starts_with("es-") {
        "Spanish".to_owned()
    } else {
        code.trim().to_owned()
    }
}

pub(crate) fn non_empty(s: &str) -> Option<&str> {
    let trimmed = s.trim();
    if trimmed.is_empty() {
        None
    } else {
        Some(trimmed)
    }
}
