use plume_core::{
    AccountId, DomainTrustPolicy, FolderPath, MailLabel, MailRule, MessageDetail, MessageSummary,
    ReplyTemplate, SavedSearch, SenderPreference, SmartFolder,
};
use plume_protocol::{
    LabelUpsertParams, MessageReadParams, MessageSearchParams, MessagesListParams,
    ReplyTemplateUpsertParams, RuleUpsertParams, SavedSearchUpsertParams,
    SecurityUpsertPolicyParams, SenderPrefUpsertParams, TrustSenderParams,
};
use serde::Serialize;
use serde_json::{Value, json};
use std::path::PathBuf;

use crate::commands::{CliArgs, ExitCode, ExportFormat};
use crate::rpc_client::call_rpc_ok;
use crate::{archive, backup, emit_cli_error, emit_cli_output};

#[allow(clippy::too_many_arguments)]
pub(crate) async fn run_export(
    args: &CliArgs,
    format: ExportFormat,
    output: Option<&PathBuf>,
    output_dir: Option<&PathBuf>,
    account: Option<&str>,
    folder: Option<&str>,
    smart: Option<&str>,
    query: Option<&str>,
    unread: bool,
    limit: Option<usize>,
    group_threads: bool,
    strip_quotes: bool,
) -> i32 {
    if output.is_some() && output_dir.is_some() {
        return emit_cli_error(
            args.json,
            ExitCode::Usage as i32,
            "cannot specify both --output and --output-dir",
        );
    }
    if !matches!(format, ExportFormat::Markdown) && (group_threads || strip_quotes) {
        return emit_cli_error(
            args.json,
            ExitCode::Usage as i32,
            "--group-threads and --strip-quotes can only be used with --format markdown",
        );
    }
    if matches!(format, ExportFormat::Mbox) && output_dir.is_some() {
        return emit_cli_error(
            args.json,
            ExitCode::Usage as i32,
            "--output-dir cannot be used with --format mbox; use --output <file.mbox>",
        );
    }
    if query.is_some() && smart.is_some() {
        return emit_cli_error(
            args.json,
            ExitCode::Usage as i32,
            "cannot specify both --query and --smart",
        );
    }
    if let Some(q) = query
        && q.trim().is_empty()
    {
        return emit_cli_error(
            args.json,
            ExitCode::Usage as i32,
            "--query must not be empty",
        );
    }

    enum MarkdownTarget {
        File(PathBuf),
        Dir(PathBuf),
    }

    let md_target = if matches!(format, ExportFormat::Markdown) {
        match (output, output_dir) {
            (Some(p), None) => Some(MarkdownTarget::File(p.clone())),
            (None, Some(p)) => Some(MarkdownTarget::Dir(p.clone())),
            _ => {
                return emit_cli_error(
                    args.json,
                    ExitCode::Usage as i32,
                    "--format markdown requires either --output <file.md> or --output-dir <dir>",
                );
            }
        }
    } else {
        None
    };

    let target = match format {
        ExportFormat::Mbox => match output {
            Some(p) => p.clone(),
            None => {
                return emit_cli_error(
                    args.json,
                    ExitCode::Usage as i32,
                    "--format mbox requires --output <file.mbox>",
                );
            }
        },
        ExportFormat::Eml => match output_dir.or(output) {
            Some(p) => p.clone(),
            None => {
                return emit_cli_error(
                    args.json,
                    ExitCode::Usage as i32,
                    "--format eml requires --output-dir <dir>",
                );
            }
        },
        ExportFormat::Markdown => PathBuf::new(),
    };

    let summaries =
        match fetch_export_summaries(args, account, folder, smart, query, unread, limit).await {
            Ok(list) => list,
            Err((code, msg)) => return emit_cli_error(args.json, code, &msg),
        };

    let mut details = Vec::with_capacity(summaries.len());
    for summary in summaries {
        let params = match serde_json::to_value(MessageReadParams {
            message_id: summary.id,
            allow_remote: false,
        }) {
            Ok(v) => v,
            Err(e) => {
                return emit_cli_error(args.json, ExitCode::RemoteError as i32, &e.to_string());
            }
        };
        let val = match call_rpc_ok(args, "messages.read", params).await {
            Ok(v) => v,
            Err((code, msg)) => return emit_cli_error(args.json, code, &msg),
        };
        match serde_json::from_value::<MessageDetail>(val) {
            Ok(detail) => details.push(detail),
            Err(e) => {
                return emit_cli_error(
                    args.json,
                    ExitCode::RemoteError as i32,
                    &format!("invalid message detail from daemon: {e}"),
                );
            }
        }
    }

    let report = match format {
        ExportFormat::Mbox => archive::export_mbox_file(&details, &target),
        ExportFormat::Eml => archive::export_eml_dir(&details, &target),
        ExportFormat::Markdown => {
            let opts = archive::MarkdownExportOptions {
                group_threads,
                strip_quotes,
            };
            match md_target {
                Some(MarkdownTarget::File(p)) => archive::export_markdown_file(&details, &p, opts),
                Some(MarkdownTarget::Dir(p)) => archive::export_markdown_dir(&details, &p, opts),
                None => unreachable!(),
            }
        }
    };
    match report {
        Ok(rep) => emit_cli_output(args.json, &rep, archive::print_export_human),
        Err(msg) => emit_cli_error(args.json, ExitCode::RemoteError as i32, &msg),
    }
}

async fn fetch_export_summaries(
    args: &CliArgs,
    account: Option<&str>,
    folder: Option<&str>,
    smart: Option<&str>,
    query: Option<&str>,
    unread: bool,
    limit: Option<usize>,
) -> Result<Vec<MessageSummary>, (i32, String)> {
    if let Some(q) = query {
        let search_limit = if unread || folder.is_some() {
            limit.unwrap_or(500).max(500)
        } else {
            limit.unwrap_or(500)
        };
        let params = serde_json::to_value(MessageSearchParams {
            query: q.to_owned(),
            account_id: account.map(AccountId::new),
            folder: folder.map(FolderPath::new),
            remote: false,
            limit: search_limit,
        })
        .map_err(|e| (ExitCode::Usage as i32, e.to_string()))?;
        let val = call_rpc_ok(args, "messages.search", params).await?;
        let mut list: Vec<MessageSummary> = serde_json::from_value(val).map_err(|e| {
            (
                ExitCode::RemoteError as i32,
                format!("invalid search result: {e}"),
            )
        })?;
        if let Some(f) = folder {
            list.retain(|m| m.folder_path.as_str().eq_ignore_ascii_case(f));
        }
        if unread {
            list.retain(|m| !m.is_read);
        }
        if let Some(max) = limit {
            list.truncate(max);
        }
        return Ok(list);
    }

    let smart_folder = match smart {
        Some(s) => Some(
            serde_json::from_value::<SmartFolder>(Value::String(s.to_owned())).map_err(|_| {
                (
                    ExitCode::Usage as i32,
                    format!("invalid smart folder '{s}'"),
                )
            })?,
        ),
        None if account.is_none() && folder.is_none() => Some(SmartFolder::UnifiedInbox),
        None => None,
    };

    let page_size = 200usize;
    let mut offset = 0usize;
    let mut all = Vec::new();
    loop {
        let remaining = limit.map(|max| max.saturating_sub(all.len()));
        if remaining == Some(0) {
            break;
        }
        let batch_limit = remaining.map_or(page_size, |r| r.min(page_size));
        let params = serde_json::to_value(MessagesListParams {
            smart_folder,
            account_id: account.map(AccountId::new),
            folder: folder.map(FolderPath::new),
            unread_only: unread,
            sender: None,
            category_filter: None,
            label_id: None,
            limit: batch_limit,
            offset,
        })
        .map_err(|e| (ExitCode::Usage as i32, e.to_string()))?;
        let val = call_rpc_ok(args, "messages.list", params).await?;
        let page: Vec<MessageSummary> = serde_json::from_value(val).map_err(|e| {
            (
                ExitCode::RemoteError as i32,
                format!("invalid list result: {e}"),
            )
        })?;
        let fetched = page.len();
        all.extend(page);
        if fetched < batch_limit {
            break;
        }
        offset += fetched;
    }
    Ok(all)
}

pub(crate) async fn run_backup(args: &CliArgs, output: &PathBuf) -> i32 {
    async fn fetch_vec<T: serde::de::DeserializeOwned>(
        args: &CliArgs,
        method: &str,
    ) -> Result<Vec<T>, (i32, String)> {
        let val = call_rpc_ok(args, method, json!({})).await?;
        serde_json::from_value(val).map_err(|e| {
            (
                ExitCode::RemoteError as i32,
                format!("invalid {method} response: {e}"),
            )
        })
    }

    let rules: Vec<MailRule> = match fetch_vec(args, "rules.list").await {
        Ok(v) => v,
        Err((c, m)) => return emit_cli_error(args.json, c, &m),
    };
    let saved_searches: Vec<SavedSearch> = match fetch_vec(args, "saved_searches.list").await {
        Ok(v) => v,
        Err((c, m)) => return emit_cli_error(args.json, c, &m),
    };
    let labels: Vec<MailLabel> = match fetch_vec(args, "labels.list").await {
        Ok(v) => v,
        Err((c, m)) => return emit_cli_error(args.json, c, &m),
    };
    let templates: Vec<ReplyTemplate> = match fetch_vec(args, "templates.list").await {
        Ok(v) => v,
        Err((c, m)) => return emit_cli_error(args.json, c, &m),
    };
    let sender_preferences: Vec<SenderPreference> = match fetch_vec(args, "sender_prefs.list").await
    {
        Ok(v) => v,
        Err((c, m)) => return emit_cli_error(args.json, c, &m),
    };
    let trusted_senders: Vec<String> = match fetch_vec(args, "privacy.list_trusted").await {
        Ok(v) => v,
        Err((c, m)) => return emit_cli_error(args.json, c, &m),
    };
    let domain_policies: Vec<DomainTrustPolicy> =
        match fetch_vec(args, "security.list_policies").await {
            Ok(v) => v,
            Err((c, m)) => return emit_cli_error(args.json, c, &m),
        };

    let now_ts = time::OffsetDateTime::now_utc().unix_timestamp();
    let bundle = match backup::PlumeBackupBundle::new(
        now_ts,
        rules,
        saved_searches,
        labels,
        templates,
        sender_preferences,
        trusted_senders,
        domain_policies,
    ) {
        Ok(b) => b,
        Err(m) => return emit_cli_error(args.json, ExitCode::RemoteError as i32, &m),
    };

    if let Some(parent) = output.parent().filter(|p| !p.as_os_str().is_empty())
        && let Err(e) = std::fs::create_dir_all(parent)
    {
        return emit_cli_error(
            args.json,
            ExitCode::RemoteError as i32,
            &format!("create backup dir {}: {e}", parent.display()),
        );
    }

    let bytes = match serde_json::to_vec_pretty(&bundle) {
        Ok(b) => b,
        Err(e) => return emit_cli_error(args.json, ExitCode::RemoteError as i32, &e.to_string()),
    };
    if let Err(e) = std::fs::write(output, &bytes) {
        return emit_cli_error(
            args.json,
            ExitCode::RemoteError as i32,
            &format!("write backup {}: {e}", output.display()),
        );
    }

    let report = backup::BackupReport {
        output_path: output.display().to_string(),
        schema_version: bundle.schema_version,
        exported_at_ts: bundle.exported_at_ts,
        sha256: bundle.sha256.clone(),
        total_bytes: bytes.len() as u64,
        counts: bundle.counts(),
    };
    emit_cli_output(args.json, &report, backup::print_backup_human)
}

pub(crate) async fn run_restore(args: &CliArgs, input: &PathBuf, dry_run: bool) -> i32 {
    let raw = match std::fs::read(input) {
        Ok(b) => b,
        Err(e) => {
            let code = if e.kind() == std::io::ErrorKind::NotFound {
                ExitCode::NotFound as i32
            } else {
                ExitCode::RemoteError as i32
            };
            return emit_cli_error(
                args.json,
                code,
                &format!("read backup {}: {e}", input.display()),
            );
        }
    };

    let bundle: backup::PlumeBackupBundle = match serde_json::from_slice(&raw) {
        Ok(b) => b,
        Err(e) => {
            return emit_cli_error(
                args.json,
                ExitCode::Usage as i32,
                &format!("invalid backup json: {e}"),
            );
        }
    };

    if let Err(msg) = bundle.verify() {
        return emit_cli_error(args.json, ExitCode::Usage as i32, &msg);
    }

    let counts = bundle.counts();
    if dry_run {
        let report = backup::RestoreReport {
            input_path: input.display().to_string(),
            schema_version: bundle.schema_version,
            sha256: bundle.sha256,
            dry_run: true,
            restored: counts,
        };
        return emit_cli_output(args.json, &report, backup::print_restore_human);
    }

    async fn apply_batch<T: Serialize>(
        args: &CliArgs,
        method: &str,
        items: Vec<T>,
    ) -> Result<(), (i32, String)> {
        for item in items {
            let params = serde_json::to_value(item)
                .map_err(|e| (ExitCode::RemoteError as i32, e.to_string()))?;
            let _ = call_rpc_ok(args, method, params).await?;
        }
        Ok(())
    }

    if let Err((c, m)) = apply_batch(
        args,
        "rules.upsert",
        bundle
            .rules
            .into_iter()
            .map(|rule| RuleUpsertParams { rule })
            .collect(),
    )
    .await
    {
        return emit_cli_error(args.json, c, &m);
    }
    if let Err((c, m)) = apply_batch(
        args,
        "saved_searches.upsert",
        bundle
            .saved_searches
            .into_iter()
            .map(|saved_search| SavedSearchUpsertParams { saved_search })
            .collect(),
    )
    .await
    {
        return emit_cli_error(args.json, c, &m);
    }
    if let Err((c, m)) = apply_batch(
        args,
        "labels.upsert",
        bundle
            .labels
            .into_iter()
            .map(|label| LabelUpsertParams { label })
            .collect(),
    )
    .await
    {
        return emit_cli_error(args.json, c, &m);
    }
    if let Err((c, m)) = apply_batch(
        args,
        "templates.upsert",
        bundle
            .templates
            .into_iter()
            .map(|template| ReplyTemplateUpsertParams { template })
            .collect(),
    )
    .await
    {
        return emit_cli_error(args.json, c, &m);
    }
    if let Err((c, m)) = apply_batch(
        args,
        "sender_prefs.upsert",
        bundle
            .sender_preferences
            .into_iter()
            .map(|preference| SenderPrefUpsertParams { preference })
            .collect(),
    )
    .await
    {
        return emit_cli_error(args.json, c, &m);
    }
    if let Err((c, m)) = apply_batch(
        args,
        "privacy.trust_sender",
        bundle
            .trusted_senders
            .into_iter()
            .map(|sender_address| TrustSenderParams { sender_address })
            .collect(),
    )
    .await
    {
        return emit_cli_error(args.json, c, &m);
    }
    if let Err((c, m)) = apply_batch(
        args,
        "security.upsert_policy",
        bundle
            .domain_policies
            .into_iter()
            .map(|p| SecurityUpsertPolicyParams {
                domain: p.domain,
                level: p.level,
                note: Some(p.note),
            })
            .collect(),
    )
    .await
    {
        return emit_cli_error(args.json, c, &m);
    }

    let report = backup::RestoreReport {
        input_path: input.display().to_string(),
        schema_version: bundle.schema_version,
        sha256: bundle.sha256,
        dry_run: false,
        restored: counts,
    };
    emit_cli_output(args.json, &report, backup::print_restore_human)
}
