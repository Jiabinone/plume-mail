use clap::Subcommand;
use plume_core::{AccountId, DraftRequest, EmailAddress, MessageSummary, MessageUid, SmartFolder};
use plume_protocol::{DraftSavedResult, MessagesListParams};
use std::io::Write;

use crate::commands::{CliArgs, ExitCode};

use super::{call_serialized_rpc, emit_io_err, emit_io_json, emit_io_line, opt_non_empty};

/// Subcommands for `plume drafts`.
#[derive(Debug, Subcommand)]
pub enum DraftsAction {
    /// List saved drafts
    List {
        #[arg(long)]
        account: Option<String>,
        #[arg(long, default_value_t = 30)]
        limit: usize,
    },
    /// Save a draft safely without sending (calls drafts.save, never send.enqueue)
    Save {
        #[arg(long)]
        account: String,
        #[arg(long)]
        to: Vec<String>,
        #[arg(long)]
        cc: Vec<String>,
        #[arg(long, default_value = "")]
        subject: String,
        #[arg(long, default_value = "")]
        body: String,
        #[arg(long)]
        in_reply_to: Option<String>,
        #[arg(long)]
        replace_uid: Option<u32>,
    },
}

pub(crate) async fn run_drafts(args: &CliArgs, action: &DraftsAction) -> i32 {
    run_drafts_with_io(args, action, &mut std::io::stdout(), &mut std::io::stderr()).await
}

pub(crate) async fn run_drafts_with_io<W: Write, E: Write>(
    args: &CliArgs,
    action: &DraftsAction,
    out: &mut W,
    err: &mut E,
) -> i32 {
    match action {
        DraftsAction::List { account, limit } => {
            if *limit == 0 {
                return emit_io_err(
                    out,
                    err,
                    args.json,
                    ExitCode::Usage as i32,
                    "--limit must be at least 1",
                );
            }
            let account_id = match opt_non_empty(account.as_deref(), "--account") {
                Ok(v) => v.map(AccountId::new),
                Err(msg) => return emit_io_err(out, err, args.json, ExitCode::Usage as i32, &msg),
            };
            let params = MessagesListParams {
                smart_folder: Some(SmartFolder::Drafts),
                account_id,
                folder: None,
                unread_only: false,
                sender: None,
                category_filter: None,
                label_id: None,
                limit: *limit,
                offset: 0,
            };
            let val = match call_serialized_rpc(args, "messages.list", params).await {
                Ok(v) => v,
                Err((code, msg)) => return emit_io_err(out, err, args.json, code, &msg),
            };
            if args.json {
                return emit_io_json(out, err, &val);
            }
            match serde_json::from_value::<Vec<MessageSummary>>(val) {
                Ok(drafts) => emit_io_line(out, err, &format_drafts_list_human(&drafts)),
                Err(e) => emit_io_err(
                    out,
                    err,
                    false,
                    ExitCode::RemoteError as i32,
                    &format!("invalid drafts response: {e}"),
                ),
            }
        }
        DraftsAction::Save {
            account,
            to,
            cc,
            subject,
            body,
            in_reply_to,
            replace_uid,
        } => {
            let draft = match build_draft_request(
                account,
                to,
                cc,
                subject,
                body,
                in_reply_to.as_deref(),
                *replace_uid,
            ) {
                Ok(d) => d,
                Err(msg) => return emit_io_err(out, err, args.json, ExitCode::Usage as i32, &msg),
            };
            let val = match call_serialized_rpc(args, "drafts.save", draft).await {
                Ok(v) => v,
                Err((code, msg)) => return emit_io_err(out, err, args.json, code, &msg),
            };
            if args.json {
                return emit_io_json(out, err, &val);
            }
            match serde_json::from_value::<DraftSavedResult>(val) {
                Ok(saved) => emit_io_line(
                    out,
                    err,
                    &format!(
                        "Saved draft (uid: {}, message_id: {})",
                        saved.uid.0, saved.message_id
                    ),
                ),
                Err(e) => emit_io_err(
                    out,
                    err,
                    false,
                    ExitCode::RemoteError as i32,
                    &format!("invalid drafts.save response: {e}"),
                ),
            }
        }
    }
}

fn build_draft_request(
    account: &str,
    to: &[String],
    cc: &[String],
    subject: &str,
    body: &str,
    in_reply_to: Option<&str>,
    replace_uid: Option<u32>,
) -> Result<DraftRequest, String> {
    let acct = account.trim();
    if acct.is_empty() {
        return Err("--account must not be empty".to_owned());
    }
    let uid = match replace_uid {
        Some(0) => return Err("--replace-uid must be a positive integer".to_owned()),
        Some(u) => Some(MessageUid(u)),
        None => None,
    };
    Ok(DraftRequest {
        account_id: AccountId::new(acct),
        replace_uid: uid,
        to: parse_email_list(to, "--to")?,
        cc: parse_email_list(cc, "--cc")?,
        bcc: vec![],
        subject: subject.to_owned(),
        text_body: body.to_owned(),
        html_body: None,
        in_reply_to: opt_non_empty(in_reply_to, "--in-reply-to")?.map(str::to_owned),
        references: vec![],
    })
}

fn parse_email_list(raw: &[String], flag: &str) -> Result<Vec<EmailAddress>, String> {
    raw.iter()
        .map(|s| {
            let t = s.trim();
            if t.is_empty() {
                Err(format!("{flag} address must not be empty"))
            } else {
                Ok(EmailAddress::new(None, t))
            }
        })
        .collect()
}

fn format_drafts_list_human(drafts: &[MessageSummary]) -> String {
    if drafts.is_empty() {
        return "No drafts.".to_owned();
    }
    let mut lines = vec![format!("Drafts ({}):", drafts.len())];
    for d in drafts {
        let to_str = if d.to.is_empty() {
            "(no recipients)".to_owned()
        } else {
            d.to.iter()
                .map(|a| a.address.as_str())
                .collect::<Vec<_>>()
                .join(", ")
        };
        let subj = if d.subject.trim().is_empty() {
            "(No Subject)"
        } else {
            d.subject.trim()
        };
        lines.push(format!(
            "  - [{}] {} | to: {} | uid:{} | id:{}",
            d.account_id, subj, to_str, d.uid.0, d.id
        ));
    }
    lines.join("\n")
}
