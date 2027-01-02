#![forbid(unsafe_code)]

use plume_core::{AiSummaryResult, Result};

use crate::AiClient;
use crate::parsers::{parse_streaming_summary, reply_subject_for};
use crate::tasks::describe_language;

impl AiClient {
    /// Streams both answer text deltas (`on_delta`) and model reasoning/thinking deltas
    /// (`on_reasoning`) for reader email summarization via [`Self::complete_with_reasoning_stream`].
    ///
    /// Returns the parsed [`AiSummaryResult`] together with the accumulated reasoning summary text.
    pub async fn summarize_stream_with_reasoning<FA, FR>(
        &self,
        subject: &str,
        body: &str,
        output_language: Option<&str>,
        mut on_delta: FA,
        mut on_reasoning: FR,
    ) -> Result<(AiSummaryResult, String)>
    where
        FA: FnMut(String) + Send,
        FR: FnMut(String) + Send,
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
        let out = self
            .complete_with_reasoning_stream(&system, &prompt, &mut on_delta, &mut on_reasoning)
            .await?;
        Ok((parse_streaming_summary(&out.text), out.reasoning))
    }

    /// Streams both reply body deltas (`on_delta`) and model reasoning/thinking deltas
    /// (`on_reasoning`) for AI draft reply generation via [`Self::complete_with_reasoning_stream`].
    ///
    /// Returns `(reply_subject, reply_body, reasoning_summary)`.
    #[allow(clippy::too_many_arguments)]
    pub async fn draft_reply_stream_with_reasoning<FA, FR>(
        &self,
        subject: &str,
        from: &str,
        body: &str,
        instruction: Option<&str>,
        output_language: Option<&str>,
        mut on_delta: FA,
        mut on_reasoning: FR,
    ) -> Result<(String, String, String)>
    where
        FA: FnMut(String) + Send,
        FR: FnMut(String) + Send,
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
        let out = self
            .complete_with_reasoning_stream(&system, &prompt, &mut on_delta, &mut on_reasoning)
            .await?;
        let reply_subject = reply_subject_for(subject);
        Ok((reply_subject, out.text, out.reasoning))
    }
}
