use plume_core::{
    AccountColor, AccountConfig, AccountId, AccountProtocol, AttachmentMeta, EmailAddress,
    FolderInfo, FolderPath, MessageId, MessageUid, SendRequest, SpecialUse,
};
use plume_store::{Store, UpsertMessageInput};

pub async fn seed_demo_data(store: &Store) -> Result<(), plume_store::StoreError> {
    if !store.list_account_configs().await?.is_empty() {
        return Ok(());
    }

    let now = time::OffsetDateTime::now_utc().unix_timestamp();

    let accounts = vec![
        AccountConfig {
            id: AccountId::new("gmail"),
            display_name: "Personal Gmail".to_owned(),
            email: EmailAddress::new(Some("Jiabin".to_owned()), "jiabin@gmail.com"),
            color: AccountColor::Blue,
            protocol: AccountProtocol::ImapSmtp,
            enabled: true,
            proxy: Some("socks5h://127.0.0.1:7890".to_owned()),
            sync_on_start: true,
            imap: None,
            smtp: None,
            jmap_session_url: None,
            oauth: None,
            secret: None,
        },
        AccountConfig {
            id: AccountId::new("work"),
            display_name: "Work AliMail".to_owned(),
            email: EmailAddress::new(Some("Jiabin Feng".to_owned()), "jiabin@studio.example.com"),
            color: AccountColor::Indigo,
            protocol: AccountProtocol::ImapSmtp,
            enabled: true,
            proxy: None,
            sync_on_start: true,
            imap: None,
            smtp: None,
            jmap_session_url: None,
            oauth: None,
            secret: None,
        },
        AccountConfig {
            id: AccountId::new("icloud"),
            display_name: "iCloud".to_owned(),
            email: EmailAddress::new(Some("Jiabin".to_owned()), "jiabin@icloud.com"),
            color: AccountColor::Teal,
            protocol: AccountProtocol::ImapSmtp,
            enabled: true,
            proxy: None,
            sync_on_start: true,
            imap: None,
            smtp: None,
            jmap_session_url: None,
            oauth: None,
            secret: None,
        },
    ];

    for acct in &accounts {
        store.upsert_account(acct.clone()).await?;
        store
            .set_account_state(
                acct.id.clone(),
                plume_core::AccountSyncState::Connected,
                Some(now),
                None,
            )
            .await?;
        let folders = vec![
            FolderInfo {
                account_id: acct.id.clone(),
                path: FolderPath::new("INBOX"),
                display_name: "Inbox".to_owned(),
                special_use: SpecialUse::Inbox,
                unread_count: 0,
                total_count: 0,
            },
            FolderInfo {
                account_id: acct.id.clone(),
                path: FolderPath::new("Sent"),
                display_name: "Sent".to_owned(),
                special_use: SpecialUse::Sent,
                unread_count: 0,
                total_count: 0,
            },
            FolderInfo {
                account_id: acct.id.clone(),
                path: FolderPath::new("Drafts"),
                display_name: "Drafts".to_owned(),
                special_use: SpecialUse::Drafts,
                unread_count: 0,
                total_count: 0,
            },
            FolderInfo {
                account_id: acct.id.clone(),
                path: FolderPath::new("Archive"),
                display_name: "Archive".to_owned(),
                special_use: SpecialUse::Archive,
                unread_count: 0,
                total_count: 0,
            },
            FolderInfo {
                account_id: acct.id.clone(),
                path: FolderPath::new("Trash"),
                display_name: "Trash".to_owned(),
                special_use: SpecialUse::Trash,
                unread_count: 0,
                total_count: 0,
            },
        ];
        store.upsert_folders(acct.id.clone(), folders).await?;
    }

    let demo_messages = vec![
        UpsertMessageInput {
            id: MessageId::new("gmail:INBOX:101"),
            account_id: AccountId::new("gmail"),
            folder_path: FolderPath::new("INBOX"),
            uid: MessageUid(101),
            message_id_header: Some("<gh-otp-101@github.com>".to_owned()),
            thread_id: "thread-gh-otp".to_owned(),
            in_reply_to: None,
            references: vec![],
            subject: "[GitHub] Please verify your device".to_owned(),
            from_name: Some("GitHub".to_owned()),
            from_addr: "noreply@github.com".to_owned(),
            to: vec![EmailAddress::new(Some("Jiabin".to_owned()), "jiabin@gmail.com")],
            cc: vec![],
            date_ts: now - 120,
            snippet: "A sign in attempt requires further verification. Verification code: 482910 (expires in 15 minutes).".to_owned(),
            text_body: "Hey jiabinfeng!\n\nA sign in attempt requires further verification because we did not recognize your device.\n\nVerification code: 482910\n\nThis code will expire in 15 minutes. If you did not attempt to sign in, please update your password immediately.".to_owned(),
            html_body: Some(r#"<div style="font-family:-apple-system,sans-serif;max-width:560px;line-height:1.6">
                <h2 style="margin-bottom:8px">Verify your device</h2>
                <p>A sign in attempt requires further verification because we did not recognize your device.</p>
                <div style="background:rgba(10,132,255,0.10);border:1px solid rgba(10,132,255,0.25);border-radius:10px;padding:16px;text-align:center;margin:20px 0">
                  <div style="font-size:12px;opacity:0.7;margin-bottom:4px">VERIFICATION CODE</div>
                  <div style="font-size:28px;font-weight:700;letter-spacing:6px;font-family:ui-monospace,monospace">482910</div>
                </div>
                <p style="font-size:13px;opacity:0.75">Expires in 15 minutes. Location: Shanghai, CN · macOS Safari.</p>
            </div>"#.to_owned()),
            attachments: vec![],
            is_read: false,
            is_starred: false,
            is_draft: false,
            needs_reply: false,
            snooze_until_ts: None,
            follow_up_at_ts: None,
            otp_code: Some("482910".to_owned()),
            otp_service: Some("GitHub".to_owned()),
            raw_size: 2048,
        },
        UpsertMessageInput {
            id: MessageId::new("work:INBOX:201"),
            account_id: AccountId::new("work"),
            folder_path: FolderPath::new("INBOX"),
            uid: MessageUid(201),
            message_id_header: Some("<design-review-3@studio.example.com>".to_owned()),
            thread_id: "thread-design-review".to_owned(),
            in_reply_to: Some("<design-review-2@studio.example.com>".to_owned()),
            references: vec!["<design-review-1@studio.example.com>".to_owned(), "<design-review-2@studio.example.com>".to_owned()],
            subject: "Re: Plume macOS 原生客户端视觉与交互定稿评审".to_owned(),
            from_name: Some("林知遥".to_owned()),
            from_addr: "zhiyao.lin@studio.example.com".to_owned(),
            to: vec![EmailAddress::new(Some("Jiabin Feng".to_owned()), "jiabin@studio.example.com")],
            cc: vec![EmailAddress::new(Some("Product".to_owned()), "product@studio.example.com")],
            date_ts: now - 900,
            snippet: "三栏毛玻璃和验证码胶囊的质感很克制，附件是更新后的图标规范与快捷键对照表，方便的话今天下午 4 点前确认一下？".to_owned(),
            text_body: "Hi Jiabin,\n\n三栏毛玻璃和验证码胶囊的质感很克制，整体阅读节奏很舒服。\n\n附件是更新后的图标规范与快捷键对照表，有两个细节需要你拍板：\n1. 撤销发送默认窗口是否保持 5 秒（可在偏好设置调成 10 秒/20 秒）\n2. 远程追踪像素默认拦截后，是否同时在邮件顶部提供「始终信任此发件人」一键按钮\n\n方便的话今天下午 4 点前回复确认一下？\n\nBest,\n知遥".to_owned(),
            html_body: Some(r#"<div style="font-family:-apple-system,sans-serif;line-height:1.7">
                <p>Hi Jiabin,</p>
                <p>三栏毛玻璃和验证码胶囊的质感很克制，整体阅读节奏很舒服。</p>
                <p>附件是更新后的图标规范与快捷键对照表，有两个细节需要你拍板：</p>
                <ol>
                  <li>撤销发送默认窗口是否保持 <strong>5 秒</strong>（可在偏好设置调成 10 秒 / 20 秒）</li>
                  <li>远程追踪像素默认拦截后，是否同时在邮件顶部提供「<strong>始终信任此发件人</strong>」一键按钮</li>
                </ol>
                <p>方便的话今天下午 4 点前回复确认一下？</p>
                <p style="opacity:0.75">Best,<br/>知遥</p>
            </div>"#.to_owned()),
            attachments: vec![
                AttachmentMeta {
                    part_id: "0".to_owned(),
                    filename: "Plume-HIG-Checklist.txt".to_owned(),
                    content_type: "text/plain".to_owned(),
                    size_bytes: 512,
                    content_id: None,
                    is_inline: false,
                },
                AttachmentMeta {
                    part_id: "1".to_owned(),
                    filename: "Shortcuts-Reference.md".to_owned(),
                    content_type: "text/markdown".to_owned(),
                    size_bytes: 768,
                    content_id: None,
                    is_inline: false,
                },
            ],
            is_read: false,
            is_starred: true,
            is_draft: false,
            needs_reply: true,
            snooze_until_ts: None,
            follow_up_at_ts: None,
            otp_code: None,
            otp_service: None,
            raw_size: 4096,
        },
        UpsertMessageInput {
            id: MessageId::new("work:INBOX:200"),
            account_id: AccountId::new("work"),
            folder_path: FolderPath::new("INBOX"),
            uid: MessageUid(200),
            message_id_header: Some("<design-review-1@studio.example.com>".to_owned()),
            thread_id: "thread-design-review".to_owned(),
            in_reply_to: None,
            references: vec![],
            subject: "Plume macOS 原生客户端视觉与交互定稿评审".to_owned(),
            from_name: Some("林知遥".to_owned()),
            from_addr: "zhiyao.lin@studio.example.com".to_owned(),
            to: vec![EmailAddress::new(Some("Jiabin Feng".to_owned()), "jiabin@studio.example.com")],
            cc: vec![],
            date_ts: now - 14_400,
            snippet: "我整理了首版 macOS SwiftUI 界面走查清单，重点关注深浅色对比度、字体层级与快捷键可达性。".to_owned(),
            text_body: "我整理了首版 macOS SwiftUI 界面走查清单，重点关注深浅色对比度、字体层级与快捷键可达性。".to_owned(),
            html_body: None,
            attachments: vec![],
            is_read: true,
            is_starred: false,
            is_draft: false,
            needs_reply: false,
            snooze_until_ts: None,
            follow_up_at_ts: None,
            otp_code: None,
            otp_service: None,
            raw_size: 1024,
        },
        UpsertMessageInput {
            id: MessageId::new("work:INBOX:202"),
            account_id: AccountId::new("work"),
            folder_path: FolderPath::new("INBOX"),
            uid: MessageUid(202),
            message_id_header: Some("<aliyun-otp-202@aliyun.com>".to_owned()),
            thread_id: "thread-aliyun-otp".to_owned(),
            in_reply_to: None,
            references: vec![],
            subject: "【阿里云】登录验证码通知".to_owned(),
            from_name: Some("阿里云安全中心".to_owned()),
            from_addr: "security@notice.aliyun.com".to_owned(),
            to: vec![EmailAddress::new(Some("Jiabin Feng".to_owned()), "jiabin@studio.example.com")],
            cc: vec![],
            date_ts: now - 1800,
            snippet: "您的登录验证码为：739204，5分钟内有效，请勿向他人泄露。".to_owned(),
            text_body: "尊敬的阿里云用户：\n\n您正在通过新设备登录控制台，您的登录验证码为：739204，5分钟内有效。\n如非本人操作，请及时检查账号安全设置。".to_owned(),
            html_body: None,
            attachments: vec![],
            is_read: false,
            is_starred: false,
            is_draft: false,
            needs_reply: false,
            snooze_until_ts: None,
            follow_up_at_ts: None,
            otp_code: Some("739204".to_owned()),
            otp_service: Some("阿里云".to_owned()),
            raw_size: 1200,
        },
        UpsertMessageInput {
            id: MessageId::new("gmail:INBOX:102"),
            account_id: AccountId::new("gmail"),
            folder_path: FolderPath::new("INBOX"),
            uid: MessageUid(102),
            message_id_header: Some("<newsletter-102@designweekly.io>".to_owned()),
            thread_id: "thread-newsletter".to_owned(),
            in_reply_to: None,
            references: vec![],
            subject: "Interface Craft #148 — Designing Fluid Native macOS Apps".to_owned(),
            from_name: Some("Interface Craft Weekly".to_owned()),
            from_addr: "digest@designweekly.io".to_owned(),
            to: vec![EmailAddress::new(Some("Jiabin".to_owned()), "jiabin@gmail.com")],
            cc: vec![],
            date_ts: now - 5400,
            snippet: "Why critically damped springs, optical typography sizing, and zero-latency direct manipulation define great desktop software.".to_owned(),
            text_body: "Interface Craft #148\n\nThis week we explore why critically damped springs, optical typography sizing, and zero-latency direct manipulation define great desktop software.\n\n1. Kill input latency before polishing transitions\n2. Use translucency to encode spatial hierarchy, never decoration\n3. Protect user privacy by blocking remote tracking pixels by default.".to_owned(),
            html_body: Some(r#"<div style="font-family:-apple-system,sans-serif;max-width:600px;line-height:1.65">
                <h2>Interface Craft #148</h2>
                <p>This week we explore why critically damped springs, optical typography sizing, and zero-latency direct manipulation define great desktop software.</p>
                <img src="https://cdn.designweekly.io/issues/148/hero.jpg" width="520" height="200" />
                <ul>
                  <li><strong>Kill input latency</strong> before polishing transitions</li>
                  <li><strong>Use translucency</strong> to encode spatial hierarchy, never decoration</li>
                  <li><strong>Protect privacy</strong> by blocking remote tracking pixels by default</li>
                </ul>
                <img src="https://track.designweekly.io/open/pixel.gif?u=demo" width="1" height="1" />
            </div>"#.to_owned()),
            attachments: vec![],
            is_read: false,
            is_starred: false,
            is_draft: false,
            needs_reply: false,
            snooze_until_ts: None,
            follow_up_at_ts: None,
            otp_code: None,
            otp_service: None,
            raw_size: 3200,
        },
        UpsertMessageInput {
            id: MessageId::new("icloud:INBOX:301"),
            account_id: AccountId::new("icloud"),
            folder_path: FolderPath::new("INBOX"),
            uid: MessageUid(301),
            message_id_header: Some("<apple-otp-301@id.apple.com>".to_owned()),
            thread_id: "thread-apple-otp".to_owned(),
            in_reply_to: None,
            references: vec![],
            subject: "Verify your Apple Account".to_owned(),
            from_name: Some("Apple".to_owned()),
            from_addr: "appleid@id.apple.com".to_owned(),
            to: vec![EmailAddress::new(Some("Jiabin".to_owned()), "jiabin@icloud.com")],
            cc: vec![],
            date_ts: now - 7200,
            snippet: "Enter this verification code to continue: 839201".to_owned(),
            text_body: "Dear Jiabin,\n\nEnter this verification code to continue signing in to your Apple Account:\n\n839201\n\nIf you didn't request this code, you can safely ignore this email.".to_owned(),
            html_body: None,
            attachments: vec![],
            is_read: true,
            is_starred: false,
            is_draft: false,
            needs_reply: false,
            snooze_until_ts: None,
            follow_up_at_ts: None,
            otp_code: Some("839201".to_owned()),
            otp_service: Some("Apple".to_owned()),
            raw_size: 1100,
        },
        UpsertMessageInput {
            id: MessageId::new("gmail:INBOX:103"),
            account_id: AccountId::new("gmail"),
            folder_path: FolderPath::new("INBOX"),
            uid: MessageUid(103),
            message_id_header: Some("<alex-dinner-103@gmail.com>".to_owned()),
            thread_id: "thread-alex-dinner".to_owned(),
            in_reply_to: None,
            references: vec![],
            subject: "周末徒步 + 咖啡路线确认".to_owned(),
            from_name: Some("Alex Chen".to_owned()),
            from_addr: "alex.chen@gmail.com".to_owned(),
            to: vec![EmailAddress::new(Some("Jiabin".to_owned()), "jiabin@gmail.com")],
            cc: vec![],
            date_ts: now - 10_800,
            snippet: "周六上午 9 点出发来得及吗？我们可以在山脚那家手冲馆集合，顺便聊聊你的新 Rust 项目。".to_owned(),
            text_body: "Hi Jiabin,\n\n周六上午 9 点出发来得及吗？我们可以在山脚那家手冲馆集合，顺便聊聊你的新 Rust 邮件客户端项目。\n\n看到后回我一声~\nAlex".to_owned(),
            html_body: None,
            attachments: vec![],
            is_read: false,
            is_starred: false,
            is_draft: false,
            needs_reply: true,
            snooze_until_ts: None,
            follow_up_at_ts: None,
            otp_code: None,
            otp_service: None,
            raw_size: 980,
        },
        UpsertMessageInput {
            id: MessageId::new("work:INBOX:203"),
            account_id: AccountId::new("work"),
            folder_path: FolderPath::new("INBOX"),
            uid: MessageUid(203),
            message_id_header: Some("<snoozed-203@vendor.io>".to_owned()),
            thread_id: "thread-snoozed".to_owned(),
            in_reply_to: None,
            references: vec![],
            subject: "Q1 Cloud Infrastructure Renewal Quote".to_owned(),
            from_name: Some("CloudOps Billing".to_owned()),
            from_addr: "billing@cloudops.io".to_owned(),
            to: vec![EmailAddress::new(Some("Jiabin Feng".to_owned()), "jiabin@studio.example.com")],
            cc: vec![],
            date_ts: now - 86_400,
            snippet: "Attached is your Q1 dedicated ARM64 cluster renewal quote. Snoozed until tomorrow morning.".to_owned(),
            text_body: "Hello,\n\nPlease review the attached Q1 renewal quote for your ARM64 nodes before Friday.\n\nRegards,\nCloudOps".to_owned(),
            html_body: None,
            attachments: vec![],
            is_read: true,
            is_starred: false,
            is_draft: false,
            needs_reply: false,
            snooze_until_ts: Some(now + 43_200),
            follow_up_at_ts: None,
            otp_code: None,
            otp_service: None,
            raw_size: 1400,
        },
        UpsertMessageInput {
            id: MessageId::new("work:Sent:204"),
            account_id: AccountId::new("work"),
            folder_path: FolderPath::new("Sent"),
            uid: MessageUid(204),
            message_id_header: Some("<followup-204@studio.example.com>".to_owned()),
            thread_id: "thread-followup".to_owned(),
            in_reply_to: None,
            references: vec![],
            subject: "API Contract Proposal for External Agents".to_owned(),
            from_name: Some("Jiabin Feng".to_owned()),
            from_addr: "jiabin@studio.example.com".to_owned(),
            to: vec![EmailAddress::new(Some("David".to_owned()), "david@partner.dev")],
            cc: vec![],
            date_ts: now - 172_800,
            snippet: "Hi David, sharing the JSON-RPC + SSE contract for Plume daemon integration. Let me know your thoughts.".to_owned(),
            text_body: "Hi David,\n\nSharing the JSON-RPC + SSE contract for Plume daemon integration. Let me know if the bearer auth and idempotency key model works for your agents.\n\nBest,\nJiabin".to_owned(),
            html_body: None,
            attachments: vec![],
            is_read: true,
            is_starred: false,
            is_draft: false,
            needs_reply: false,
            snooze_until_ts: None,
            follow_up_at_ts: Some(now + 86_400),
            otp_code: None,
            otp_service: None,
            raw_size: 1024,
        },
        UpsertMessageInput {
            id: MessageId::new("work:Drafts:205"),
            account_id: AccountId::new("work"),
            folder_path: FolderPath::new("Drafts"),
            uid: MessageUid(205),
            message_id_header: Some("<draft-205@studio.example.com>".to_owned()),
            thread_id: "thread-draft-205".to_owned(),
            in_reply_to: None,
            references: vec![],
            subject: "Plume v0.1 Release Notes (Draft)".to_owned(),
            from_name: Some("Jiabin Feng".to_owned()),
            from_addr: "jiabin@studio.example.com".to_owned(),
            to: vec![EmailAddress::new(Some("Team".to_owned()), "team@studio.example.com")],
            cc: vec![],
            date_ts: now - 3600,
            snippet: "Highlights: Rust Actor daemon (~10MB RAM), Native macOS SwiftUI client, OTP auto-copy, Undo Send & Snooze.".to_owned(),
            text_body: "Highlights:\n- Rust Actor-per-Account daemon (~10MB RAM)\n- Native macOS SwiftUI client with Liquid Glass vibrancy\n- Instant verification code extraction & one-click copy\n- Undo Send, Scheduled Send, Snooze, Needs Reply & Agent CLI.".to_owned(),
            html_body: None,
            attachments: vec![],
            is_read: true,
            is_starred: false,
            is_draft: true,
            needs_reply: false,
            snooze_until_ts: None,
            follow_up_at_ts: None,
            otp_code: None,
            otp_service: None,
            raw_size: 800,
        },
    ];

    for msg in demo_messages {
        store.upsert_message(msg).await?;
    }

    // Seed a scheduled send in outbox
    let scheduled = SendRequest {
        account_id: AccountId::new("work"),
        idempotency_key: "demo-scheduled-001".to_owned(),
        to: vec![EmailAddress::new(
            Some("Team".to_owned()),
            "team@studio.example.com",
        )],
        cc: vec![],
        bcc: vec![],
        subject: "Monday Standup Agenda".to_owned(),
        text_body: "Good morning team! Here is our agenda for Monday.".to_owned(),
        html_body: None,
        in_reply_to: None,
        references: vec![],
        attachments: vec![],
        undo_window_secs: None,
        send_at_ts: Some(now + 28_800),
        follow_up_after_secs: None,
        draft_uid: None,
    };
    let _ = store.enqueue_outbox(scheduled, now, 5).await;

    // Seed a Temp Mail alias with an incoming verification email
    let alias = store
        .create_temp_alias(
            "signup-9f2a@temp.plume.local".to_owned(),
            "temp.plume.local".to_owned(),
            Some("Trial registration".to_owned()),
            now + 3600,
            now - 300,
        )
        .await?;
    let _ = store
        .insert_temp_message(
            alias.address,
            "verify@demo-saas.dev".to_owned(),
            "Your trial verification code".to_owned(),
            "Welcome! Your verification code is 619402. Expires in 10 minutes.".to_owned(),
            None,
            Some("619402".to_owned()),
            now - 180,
        )
        .await;

    Ok(())
}

pub fn demo_attachment_bytes(part_id: &str) -> (String, String, Vec<u8>) {
    match part_id {
        "0" => (
            "Plume-HIG-Checklist.txt".to_owned(),
            "text/plain".to_owned(),
            b"Plume macOS HIG Checklist:\n1. 3-column NavigationSplitView with native vibrancy\n2. Critically damped springs (dampingFraction: 1.0)\n3. Remote tracking pixels blocked by default\n4. One-click OTP copy from list, detail, and MenuBarExtra\n".to_vec(),
        ),
        _ => (
            "Shortcuts-Reference.md".to_owned(),
            "text/markdown".to_owned(),
            b"# Plume Keyboard Shortcuts\n\n- `Cmd+N`: Compose\n- `Cmd+K`: Command Palette\n- `J / K`: Next / Previous Message\n- `E`: Archive\n- `S`: Snooze\n- `U`: Toggle Read\n- `/`: Focus Search\n".to_vec(),
        ),
    }
}
